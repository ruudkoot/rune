(* Wave-B shallow PARI/GP 2.19.1 compatibility implementation covering all
   517 lower-domain mathematical GP functions over `PariGen.ctx` and `PariGen.gen`.

   Area: Mathematics

   Equivalents: PARI/GP `2.19.1` lower-domain mathematical API. *)
signature PARI_PART1 =
sig
  (* Argument list passed to a GP function (`[a1, a2, ...]`, matching GP's optional trailing arguments and flags). *)
  type args = PariGen.gen list

  (* ---- Combinatorics (21 functions) ---- *)

  (* `bernfrac ctx args` invokes PARI/GP `bernfrac` via `lib/math/nt` `Comb (bernfrac)`.

     Equivalents: PARI/GP `bernfrac`. *)
  val bernfrac : PariGen.ctx -> args -> PariGen.gen

  (* `bernpol ctx args` invokes PARI/GP `bernpol` via `lib/math/poly` `SpecialPoly (bernpol)`.

     Equivalents: PARI/GP `bernpol`. *)
  val bernpol : PariGen.ctx -> args -> PariGen.gen

  (* `bernreal ctx args` invokes PARI/GP `bernreal` via `lib/math/nt` `Comb (bernreal)`.

     Equivalents: PARI/GP `bernreal`. *)
  val bernreal : PariGen.ctx -> args -> PariGen.gen

  (* `bernvec ctx args` invokes PARI/GP `bernvec` via `lib/math/nt` `Comb (bernvec)`.

     Equivalents: PARI/GP `bernvec`. *)
  val bernvec : PariGen.ctx -> args -> PariGen.gen

  (* `binomial ctx args` invokes PARI/GP `binomial` via `lib/math/nt` `Comb (binomial)`.

     Equivalents: PARI/GP `binomial`. *)
  val binomial : PariGen.ctx -> args -> PariGen.gen

  (* `eulerfrac ctx args` invokes PARI/GP `eulerfrac` via `lib/math/nt` `Comb (eulerfrac)`.

     Equivalents: PARI/GP `eulerfrac`. *)
  val eulerfrac : PariGen.ctx -> args -> PariGen.gen

  (* `eulerianpol ctx args` invokes PARI/GP `eulerianpol` via `lib/math/poly` `SpecialPoly (eulerianpol)`.

     Equivalents: PARI/GP `eulerianpol`. *)
  val eulerianpol : PariGen.ctx -> args -> PariGen.gen

  (* `eulerpol ctx args` invokes PARI/GP `eulerpol` via `lib/math/poly` `SpecialPoly (eulerpol)`.

     Equivalents: PARI/GP `eulerpol`. *)
  val eulerpol : PariGen.ctx -> args -> PariGen.gen

  (* `eulerreal ctx args` invokes PARI/GP `eulerreal` via `lib/math/nt` `Comb (eulerreal)`.

     Equivalents: PARI/GP `eulerreal`. *)
  val eulerreal : PariGen.ctx -> args -> PariGen.gen

  (* `eulervec ctx args` invokes PARI/GP `eulervec` via `lib/math/nt` `Comb (eulervec)`.

     Equivalents: PARI/GP `eulervec`. *)
  val eulervec : PariGen.ctx -> args -> PariGen.gen

  (* `fibonacci ctx args` invokes PARI/GP `fibonacci` via `lib/math/nt` `Comb (fibonacci)`.

     Equivalents: PARI/GP `fibonacci`. *)
  val fibonacci : PariGen.ctx -> args -> PariGen.gen

  (* `hammingweight ctx args` invokes PARI/GP `hammingweight` via `lib/math/algebra` `MathBits.hammingWeight`.

     Equivalents: PARI/GP `hammingweight`. *)
  val hammingweight : PariGen.ctx -> args -> PariGen.gen

  (* `harmonic ctx args` invokes PARI/GP `harmonic` via `lib/math/nt` `Comb (harmonic)`.

     Equivalents: PARI/GP `harmonic`. *)
  val harmonic : PariGen.ctx -> args -> PariGen.gen

  (* `numbpart ctx args` invokes PARI/GP `numbpart` via `lib/math/nt` `Comb (numbpart)`.

     Equivalents: PARI/GP `numbpart`. *)
  val numbpart : PariGen.ctx -> args -> PariGen.gen

  (* `numtoperm ctx args` invokes PARI/GP `numtoperm` via `lib/math/algebra` `Perm (numtoperm)`.

     Equivalents: PARI/GP `numtoperm`. *)
  val numtoperm : PariGen.ctx -> args -> PariGen.gen

  (* `partitions ctx args` invokes PARI/GP `partitions` via `lib/math/nt` `Comb (partitions)`.

     Equivalents: PARI/GP `partitions`. *)
  val partitions : PariGen.ctx -> args -> PariGen.gen

  (* `permcycles ctx args` invokes PARI/GP `permcycles` via `lib/math/algebra` `Perm (permcycles)`.

     Equivalents: PARI/GP `permcycles`. *)
  val permcycles : PariGen.ctx -> args -> PariGen.gen

  (* `permorder ctx args` invokes PARI/GP `permorder` via `lib/math/algebra` `Perm (permorder)`.

     Equivalents: PARI/GP `permorder`. *)
  val permorder : PariGen.ctx -> args -> PariGen.gen

  (* `permsign ctx args` invokes PARI/GP `permsign` via `lib/math/algebra` `Perm (permsign)`.

     Equivalents: PARI/GP `permsign`. *)
  val permsign : PariGen.ctx -> args -> PariGen.gen

  (* `permtonum ctx args` invokes PARI/GP `permtonum` via `lib/math/algebra` `Perm (permtonum)`.

     Equivalents: PARI/GP `permtonum`. *)
  val permtonum : PariGen.ctx -> args -> PariGen.gen

  (* `stirling ctx args` invokes PARI/GP `stirling` via `lib/math/nt` `Comb (stirling)`.

     Equivalents: PARI/GP `stirling`. *)
  val stirling : PariGen.ctx -> args -> PariGen.gen

  (* ---- Conversions (62 functions) ---- *)

  (* `Col ctx args` invokes PARI/GP `Col` via `lib/compat/pari` `PariGen container/conversion (Col)`.

     Equivalents: PARI/GP `Col`. *)
  val Col : PariGen.ctx -> args -> PariGen.gen

  (* `Colrev ctx args` invokes PARI/GP `Colrev` via `lib/compat/pari` `PariGen container/conversion (Colrev)`.

     Equivalents: PARI/GP `Colrev`. *)
  val Colrev : PariGen.ctx -> args -> PariGen.gen

  (* `List ctx args` invokes PARI/GP `List` via `lib/compat/pari` `PariGen container/conversion (List)`.

     Equivalents: PARI/GP `List`. *)
  val List : PariGen.ctx -> args -> PariGen.gen

  (* `Map ctx args` invokes PARI/GP `Map` via `lib/compat/pari` `PariGen container/conversion (Map)`.

     Equivalents: PARI/GP `Map`. *)
  val Map : PariGen.ctx -> args -> PariGen.gen

  (* `Mat ctx args` invokes PARI/GP `Mat` via `lib/compat/pari` `PariGen container/conversion (Mat)`.

     Equivalents: PARI/GP `Mat`. *)
  val Mat : PariGen.ctx -> args -> PariGen.gen

  (* `Mod ctx args` invokes PARI/GP `Mod` via `lib/math/algebra` `Zn (Mod)`.

     Equivalents: PARI/GP `Mod`. *)
  val Mod : PariGen.ctx -> args -> PariGen.gen

  (* `Pol ctx args` invokes PARI/GP `Pol` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (Pol)`.

     Equivalents: PARI/GP `Pol`. *)
  val Pol : PariGen.ctx -> args -> PariGen.gen

  (* `Polrev ctx args` invokes PARI/GP `Polrev` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (Polrev)`.

     Equivalents: PARI/GP `Polrev`. *)
  val Polrev : PariGen.ctx -> args -> PariGen.gen

  (* `Qfb ctx args` invokes PARI/GP `Qfb` via `lib/math/nt` `Qfb.make`.

     Equivalents: PARI/GP `Qfb`. *)
  val Qfb : PariGen.ctx -> args -> PariGen.gen

  (* `Ser ctx args` invokes PARI/GP `Ser` via `lib/math/poly` `PowerSeries (Ser)`.

     Equivalents: PARI/GP `Ser`. *)
  val Ser : PariGen.ctx -> args -> PariGen.gen

  (* `Set ctx args` invokes PARI/GP `Set` via `lib/compat/pari` `PariGen container/conversion (Set)`.

     Equivalents: PARI/GP `Set`. *)
  val Set : PariGen.ctx -> args -> PariGen.gen

  (* `Str ctx args` invokes PARI/GP `Str` via `lib/compat/pari` `PariGen container/conversion (Str)`.

     Equivalents: PARI/GP `Str`. *)
  val Str : PariGen.ctx -> args -> PariGen.gen

  (* `Vec ctx args` invokes PARI/GP `Vec` via `lib/compat/pari` `PariGen container/conversion (Vec)`.

     Equivalents: PARI/GP `Vec`. *)
  val Vec : PariGen.ctx -> args -> PariGen.gen

  (* `Vecrev ctx args` invokes PARI/GP `Vecrev` via `lib/compat/pari` `PariGen container/conversion (Vecrev)`.

     Equivalents: PARI/GP `Vecrev`. *)
  val Vecrev : PariGen.ctx -> args -> PariGen.gen

  (* `Vecsmall ctx args` invokes PARI/GP `Vecsmall` via `lib/compat/pari` `PariGen container/conversion (Vecsmall)`.

     Equivalents: PARI/GP `Vecsmall`. *)
  val Vecsmall : PariGen.ctx -> args -> PariGen.gen

  (* `binary ctx args` invokes PARI/GP `binary` via `lib/math/algebra` `MathBits (binary)`.

     Equivalents: PARI/GP `binary`. *)
  val binary : PariGen.ctx -> args -> PariGen.gen

  (* `bitand ctx args` invokes PARI/GP `bitand` via `lib/math/algebra` `MathBits (bitand)`.

     Equivalents: PARI/GP `bitand`. *)
  val bitand : PariGen.ctx -> args -> PariGen.gen

  (* `bitclear ctx args` invokes PARI/GP `bitclear` via `lib/math/algebra` `MathBits (bitclear)`.

     Equivalents: PARI/GP `bitclear`. *)
  val bitclear : PariGen.ctx -> args -> PariGen.gen

  (* `bitflip ctx args` invokes PARI/GP `bitflip` via `lib/math/algebra` `MathBits (bitflip)`.

     Equivalents: PARI/GP `bitflip`. *)
  val bitflip : PariGen.ctx -> args -> PariGen.gen

  (* `bitneg ctx args` invokes PARI/GP `bitneg` via `lib/math/algebra` `MathBits (bitneg)`.

     Equivalents: PARI/GP `bitneg`. *)
  val bitneg : PariGen.ctx -> args -> PariGen.gen

  (* `bitnegimply ctx args` invokes PARI/GP `bitnegimply` via `lib/math/algebra` `MathBits (bitnegimply)`.

     Equivalents: PARI/GP `bitnegimply`. *)
  val bitnegimply : PariGen.ctx -> args -> PariGen.gen

  (* `bitor ctx args` invokes PARI/GP `bitor` via `lib/math/algebra` `MathBits (bitor)`.

     Equivalents: PARI/GP `bitor`. *)
  val bitor : PariGen.ctx -> args -> PariGen.gen

  (* `bitprecision ctx args` invokes PARI/GP `bitprecision` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (bitprecision)`.

     Equivalents: PARI/GP `bitprecision`. *)
  val bitprecision : PariGen.ctx -> args -> PariGen.gen

  (* `bitset ctx args` invokes PARI/GP `bitset` via `lib/math/algebra` `MathBits (bitset)`.

     Equivalents: PARI/GP `bitset`. *)
  val bitset : PariGen.ctx -> args -> PariGen.gen

  (* `bittest ctx args` invokes PARI/GP `bittest` via `lib/math/algebra` `MathBits (bittest)`.

     Equivalents: PARI/GP `bittest`. *)
  val bittest : PariGen.ctx -> args -> PariGen.gen

  (* `bitxor ctx args` invokes PARI/GP `bitxor` via `lib/math/algebra` `MathBits (bitxor)`.

     Equivalents: PARI/GP `bitxor`. *)
  val bitxor : PariGen.ctx -> args -> PariGen.gen

  (* `ceil ctx args` invokes PARI/GP `ceil` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (ceil)`.

     Equivalents: PARI/GP `ceil`. *)
  val ceil : PariGen.ctx -> args -> PariGen.gen

  (* `centerlift ctx args` invokes PARI/GP `centerlift` via `lib/math/algebra` `Zn (centerlift)`.

     Equivalents: PARI/GP `centerlift`. *)
  val centerlift : PariGen.ctx -> args -> PariGen.gen

  (* `characteristic ctx args` invokes PARI/GP `characteristic` via `lib/math/algebra` `Zn (characteristic)`.

     Equivalents: PARI/GP `characteristic`. *)
  val characteristic : PariGen.ctx -> args -> PariGen.gen

  (* `component ctx args` invokes PARI/GP `component` via `lib/compat/pari` `PariGen container/conversion (component)`.

     Equivalents: PARI/GP `component`. *)
  val component : PariGen.ctx -> args -> PariGen.gen

  (* `conj ctx args` invokes PARI/GP `conj` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (conj)`.

     Equivalents: PARI/GP `conj`. *)
  val conj : PariGen.ctx -> args -> PariGen.gen

  (* `denominator ctx args` invokes PARI/GP `denominator` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (denominator)`.

     Equivalents: PARI/GP `denominator`. *)
  val denominator : PariGen.ctx -> args -> PariGen.gen

  (* `digits ctx args` invokes PARI/GP `digits` via `lib/math/algebra` `MathBits (digits)`.

     Equivalents: PARI/GP `digits`. *)
  val digits : PariGen.ctx -> args -> PariGen.gen

  (* `exponent ctx args` invokes PARI/GP `exponent` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (exponent)`.

     Equivalents: PARI/GP `exponent`. *)
  val exponent : PariGen.ctx -> args -> PariGen.gen

  (* `floor ctx args` invokes PARI/GP `floor` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (floor)`.

     Equivalents: PARI/GP `floor`. *)
  val floor : PariGen.ctx -> args -> PariGen.gen

  (* `frac ctx args` invokes PARI/GP `frac` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (frac)`.

     Equivalents: PARI/GP `frac`. *)
  val frac : PariGen.ctx -> args -> PariGen.gen

  (* `fromdigits ctx args` invokes PARI/GP `fromdigits` via `lib/math/algebra` `MathBits (fromdigits)`.

     Equivalents: PARI/GP `fromdigits`. *)
  val fromdigits : PariGen.ctx -> args -> PariGen.gen

  (* `imag ctx args` invokes PARI/GP `imag` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (imag)`.

     Equivalents: PARI/GP `imag`. *)
  val imag : PariGen.ctx -> args -> PariGen.gen

  (* `length ctx args` invokes PARI/GP `length` via `lib/compat/pari` `PariGen container/conversion (length)`.

     Equivalents: PARI/GP `length`. *)
  val length : PariGen.ctx -> args -> PariGen.gen

  (* `lift ctx args` invokes PARI/GP `lift` via `lib/math/algebra` `Zn (lift)`.

     Equivalents: PARI/GP `lift`. *)
  val lift : PariGen.ctx -> args -> PariGen.gen

  (* `liftall ctx args` invokes PARI/GP `liftall` via `lib/compat/pari` `PariGen container/conversion (liftall)`.

     Equivalents: PARI/GP `liftall`. *)
  val liftall : PariGen.ctx -> args -> PariGen.gen

  (* `liftint ctx args` invokes PARI/GP `liftint` via `lib/math/algebra` `Zn (liftint)`.

     Equivalents: PARI/GP `liftint`. *)
  val liftint : PariGen.ctx -> args -> PariGen.gen

  (* `liftpol ctx args` invokes PARI/GP `liftpol` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (liftpol)`.

     Equivalents: PARI/GP `liftpol`. *)
  val liftpol : PariGen.ctx -> args -> PariGen.gen

  (* `norm ctx args` invokes PARI/GP `norm` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (norm)`.

     Equivalents: PARI/GP `norm`. *)
  val norm : PariGen.ctx -> args -> PariGen.gen

  (* `numerator ctx args` invokes PARI/GP `numerator` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (numerator)`.

     Equivalents: PARI/GP `numerator`. *)
  val numerator : PariGen.ctx -> args -> PariGen.gen

  (* `oo ctx args` invokes PARI/GP `oo` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (oo)`.

     Equivalents: PARI/GP `oo`. *)
  val oo : PariGen.ctx -> args -> PariGen.gen

  (* `padicprec ctx args` invokes PARI/GP `padicprec` via `lib/math/padic` `Padic.relPrec`.

     Equivalents: PARI/GP `padicprec`. *)
  val padicprec : PariGen.ctx -> args -> PariGen.gen

  (* `precision ctx args` invokes PARI/GP `precision` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (precision)`.

     Equivalents: PARI/GP `precision`. *)
  val precision : PariGen.ctx -> args -> PariGen.gen

  (* `random ctx args` invokes PARI/GP `random` via `lib/compat/pari` `PariGen container/conversion (random)`.

     Equivalents: PARI/GP `random`. *)
  val random : PariGen.ctx -> args -> PariGen.gen

  (* `real ctx args` invokes PARI/GP `real` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (real)`.

     Equivalents: PARI/GP `real`. *)
  val real : PariGen.ctx -> args -> PariGen.gen

  (* `round ctx args` invokes PARI/GP `round` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (round)`.

     Equivalents: PARI/GP `round`. *)
  val round : PariGen.ctx -> args -> PariGen.gen

  (* `serchop ctx args` invokes PARI/GP `serchop` via `lib/math/poly` `PowerSeries (serchop)`.

     Equivalents: PARI/GP `serchop`. *)
  val serchop : PariGen.ctx -> args -> PariGen.gen

  (* `serprec ctx args` invokes PARI/GP `serprec` via `lib/math/poly` `PowerSeries (serprec)`.

     Equivalents: PARI/GP `serprec`. *)
  val serprec : PariGen.ctx -> args -> PariGen.gen

  (* `simplify ctx args` invokes PARI/GP `simplify` via `lib/compat/pari` `PariGen container/conversion (simplify)`.

     Equivalents: PARI/GP `simplify`. *)
  val simplify : PariGen.ctx -> args -> PariGen.gen

  (* `sizebyte ctx args` invokes PARI/GP `sizebyte` via `lib/compat/pari` `PariGen container/conversion (sizebyte)`.

     Equivalents: PARI/GP `sizebyte`. *)
  val sizebyte : PariGen.ctx -> args -> PariGen.gen

  (* `sizedigit ctx args` invokes PARI/GP `sizedigit` via `lib/compat/pari` `PariGen container/conversion (sizedigit)`.

     Equivalents: PARI/GP `sizedigit`. *)
  val sizedigit : PariGen.ctx -> args -> PariGen.gen

  (* `truncate ctx args` invokes PARI/GP `truncate` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (truncate)`.

     Equivalents: PARI/GP `truncate`. *)
  val truncate : PariGen.ctx -> args -> PariGen.gen

  (* `valuation ctx args` invokes PARI/GP `valuation` via `lib/math/algebra` `MathBits (valuation)`.

     Equivalents: PARI/GP `valuation`. *)
  val valuation : PariGen.ctx -> args -> PariGen.gen

  (* `varhigher ctx args` invokes PARI/GP `varhigher` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (varhigher)`.

     Equivalents: PARI/GP `varhigher`. *)
  val varhigher : PariGen.ctx -> args -> PariGen.gen

  (* `variable ctx args` invokes PARI/GP `variable` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (variable)`.

     Equivalents: PARI/GP `variable`. *)
  val variable : PariGen.ctx -> args -> PariGen.gen

  (* `variables ctx args` invokes PARI/GP `variables` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (variables)`.

     Equivalents: PARI/GP `variables`. *)
  val variables : PariGen.ctx -> args -> PariGen.gen

  (* `varlower ctx args` invokes PARI/GP `varlower` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (varlower)`.

     Equivalents: PARI/GP `varlower`. *)
  val varlower : PariGen.ctx -> args -> PariGen.gen

  (* ---- L functions (17 functions) ---- *)

  (* `lfun ctx args` invokes PARI/GP `lfun` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfun)`.

     Equivalents: PARI/GP `lfun`. *)
  val lfun : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncheckfeq ctx args` invokes PARI/GP `lfuncheckfeq` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncheckfeq)`.

     Equivalents: PARI/GP `lfuncheckfeq`. *)
  val lfuncheckfeq : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncost ctx args` invokes PARI/GP `lfuncost` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncost)`.

     Equivalents: PARI/GP `lfuncost`. *)
  val lfuncost : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncreate ctx args` invokes PARI/GP `lfuncreate` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncreate)`.

     Equivalents: PARI/GP `lfuncreate`. *)
  val lfuncreate : PariGen.ctx -> args -> PariGen.gen

  (* `lfundiv ctx args` invokes PARI/GP `lfundiv` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfundiv)`.

     Equivalents: PARI/GP `lfundiv`. *)
  val lfundiv : PariGen.ctx -> args -> PariGen.gen

  (* `lfundual ctx args` invokes PARI/GP `lfundual` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfundual)`.

     Equivalents: PARI/GP `lfundual`. *)
  val lfundual : PariGen.ctx -> args -> PariGen.gen

  (* `lfunhardy ctx args` invokes PARI/GP `lfunhardy` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunhardy)`.

     Equivalents: PARI/GP `lfunhardy`. *)
  val lfunhardy : PariGen.ctx -> args -> PariGen.gen

  (* `lfuninit ctx args` invokes PARI/GP `lfuninit` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuninit)`.

     Equivalents: PARI/GP `lfuninit`. *)
  val lfuninit : PariGen.ctx -> args -> PariGen.gen

  (* `lfunlambda ctx args` invokes PARI/GP `lfunlambda` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunlambda)`.

     Equivalents: PARI/GP `lfunlambda`. *)
  val lfunlambda : PariGen.ctx -> args -> PariGen.gen

  (* `lfunmul ctx args` invokes PARI/GP `lfunmul` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunmul)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val lfunmul : PariGen.ctx -> args -> PariGen.gen

  (* `lfunorderzero ctx args` invokes PARI/GP `lfunorderzero` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunorderzero)`.

     Equivalents: PARI/GP `lfunorderzero`. *)
  val lfunorderzero : PariGen.ctx -> args -> PariGen.gen

  (* `lfunrootres ctx args` invokes PARI/GP `lfunrootres` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunrootres)`.

     Equivalents: PARI/GP `lfunrootres`. *)
  val lfunrootres : PariGen.ctx -> args -> PariGen.gen

  (* `lfunshift ctx args` invokes PARI/GP `lfunshift` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunshift)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val lfunshift : PariGen.ctx -> args -> PariGen.gen

  (* `lfuntheta ctx args` invokes PARI/GP `lfuntheta` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuntheta)`.

     Equivalents: PARI/GP `lfuntheta`. *)
  val lfuntheta : PariGen.ctx -> args -> PariGen.gen

  (* `lfunthetacost ctx args` invokes PARI/GP `lfunthetacost` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetacost)`.

     Equivalents: PARI/GP `lfunthetacost`. *)
  val lfunthetacost : PariGen.ctx -> args -> PariGen.gen

  (* `lfunthetainit ctx args` invokes PARI/GP `lfunthetainit` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetainit)`.

     Equivalents: PARI/GP `lfunthetainit`. *)
  val lfunthetainit : PariGen.ctx -> args -> PariGen.gen

  (* `lfunzeros ctx args` invokes PARI/GP `lfunzeros` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunzeros)`.

     Equivalents: PARI/GP `lfunzeros`. *)
  val lfunzeros : PariGen.ctx -> args -> PariGen.gen

  (* ---- Linear algebra (91 functions) ---- *)

  (* `algdep ctx args` invokes PARI/GP `algdep` via `lib/math/linalg` `Lattice (algdep)`.

     Equivalents: PARI/GP `algdep`. *)
  val algdep : PariGen.ctx -> args -> PariGen.gen

  (* `charpoly ctx args` invokes PARI/GP `charpoly` via `lib/math/linalg` `IntMat / RatMat (charpoly)`.

     Equivalents: PARI/GP `charpoly`. *)
  val charpoly : PariGen.ctx -> args -> PariGen.gen

  (* `concat ctx args` invokes PARI/GP `concat` via `lib/math/linalg` `IntMat / RatMat / MatCtx (concat)`.

     Equivalents: PARI/GP `concat`. *)
  val concat : PariGen.ctx -> args -> PariGen.gen

  (* `dirpowers ctx args` invokes PARI/GP `dirpowers` via `lib/math/nt` `ArithFn.dirPowers`.

     Equivalents: PARI/GP `dirpowers`. *)
  val dirpowers : PariGen.ctx -> args -> PariGen.gen

  (* `forqfvec ctx args` invokes PARI/GP `forqfvec` via `lib/math/linalg` `Lattice (forqfvec)`.

     Equivalents: PARI/GP `forqfvec`. *)
  val forqfvec : PariGen.ctx -> args -> PariGen.gen

  (* `lindep ctx args` invokes PARI/GP `lindep` via `lib/math/linalg` `Lattice (lindep)`.

     Equivalents: PARI/GP `lindep`. *)
  val lindep : PariGen.ctx -> args -> PariGen.gen

  (* `matadjoint ctx args` invokes PARI/GP `matadjoint` via `lib/math/linalg` `IntMat / RatMat (matadjoint)`.

     Equivalents: PARI/GP `matadjoint`. *)
  val matadjoint : PariGen.ctx -> args -> PariGen.gen

  (* `matcompanion ctx args` invokes PARI/GP `matcompanion` via `lib/math/linalg` `IntMat / RatMat (matcompanion)`.

     Equivalents: PARI/GP `matcompanion`. *)
  val matcompanion : PariGen.ctx -> args -> PariGen.gen

  (* `matconcat ctx args` invokes PARI/GP `matconcat` via `lib/math/linalg` `IntMat / RatMat (matconcat)`.

     Equivalents: PARI/GP `matconcat`. *)
  val matconcat : PariGen.ctx -> args -> PariGen.gen

  (* `matdet ctx args` invokes PARI/GP `matdet` via `lib/math/linalg` `IntMat / RatMat (matdet)`.

     Equivalents: PARI/GP `matdet`. *)
  val matdet : PariGen.ctx -> args -> PariGen.gen

  (* `matdetint ctx args` invokes PARI/GP `matdetint` via `lib/math/linalg` `IntMat / RatMat (matdetint)`.

     Equivalents: PARI/GP `matdetint`. *)
  val matdetint : PariGen.ctx -> args -> PariGen.gen

  (* `matdetmod ctx args` invokes PARI/GP `matdetmod` via `lib/math/linalg` `MatCtx (matdetmod)`.

     Equivalents: PARI/GP `matdetmod`. *)
  val matdetmod : PariGen.ctx -> args -> PariGen.gen

  (* `matdiagonal ctx args` invokes PARI/GP `matdiagonal` via `lib/math/linalg` `IntMat / RatMat (matdiagonal)`.

     Equivalents: PARI/GP `matdiagonal`. *)
  val matdiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `mateigen ctx args` invokes PARI/GP `mateigen` via `lib/math/linalg` `QuadForm (mateigen)`.

     Equivalents: PARI/GP `mateigen`. *)
  val mateigen : PariGen.ctx -> args -> PariGen.gen

  (* `matfrobenius ctx args` invokes PARI/GP `matfrobenius` via `lib/math/linalg` `IntMat / RatMat (matfrobenius)`.

     Equivalents: PARI/GP `matfrobenius`. *)
  val matfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `mathess ctx args` invokes PARI/GP `mathess` via `lib/math/linalg` `IntMat / RatMat (mathess)`.

     Equivalents: PARI/GP `mathess`. *)
  val mathess : PariGen.ctx -> args -> PariGen.gen

  (* `mathilbert ctx args` invokes PARI/GP `mathilbert` via `lib/math/linalg` `IntMat / RatMat (mathilbert)`.

     Equivalents: PARI/GP `mathilbert`. *)
  val mathilbert : PariGen.ctx -> args -> PariGen.gen

  (* `mathnf ctx args` invokes PARI/GP `mathnf` via `lib/math/linalg` `IntMat / RatMat (mathnf)`.

     Equivalents: PARI/GP `mathnf`. *)
  val mathnf : PariGen.ctx -> args -> PariGen.gen

  (* `mathnfmod ctx args` invokes PARI/GP `mathnfmod` via `lib/math/linalg` `IntMat / RatMat (mathnfmod)`.

     Equivalents: PARI/GP `mathnfmod`. *)
  val mathnfmod : PariGen.ctx -> args -> PariGen.gen

  (* `mathnfmodid ctx args` invokes PARI/GP `mathnfmodid` via `lib/math/linalg` `IntMat / RatMat (mathnfmodid)`.

     Equivalents: PARI/GP `mathnfmodid`. *)
  val mathnfmodid : PariGen.ctx -> args -> PariGen.gen

  (* `mathouseholder ctx args` invokes PARI/GP `mathouseholder` via `lib/math/linalg` `QuadForm (mathouseholder)`.

     Equivalents: PARI/GP `mathouseholder`. *)
  val mathouseholder : PariGen.ctx -> args -> PariGen.gen

  (* `matid ctx args` invokes PARI/GP `matid` via `lib/math/linalg` `IntMat / RatMat (matid)`.

     Equivalents: PARI/GP `matid`. *)
  val matid : PariGen.ctx -> args -> PariGen.gen

  (* `matimage ctx args` invokes PARI/GP `matimage` via `lib/math/linalg` `IntMat / RatMat (matimage)`.

     Equivalents: PARI/GP `matimage`. *)
  val matimage : PariGen.ctx -> args -> PariGen.gen

  (* `matimagecompl ctx args` invokes PARI/GP `matimagecompl` via `lib/math/linalg` `IntMat / RatMat (matimagecompl)`.

     Equivalents: PARI/GP `matimagecompl`. *)
  val matimagecompl : PariGen.ctx -> args -> PariGen.gen

  (* `matimagemod ctx args` invokes PARI/GP `matimagemod` via `lib/math/linalg` `MatCtx (matimagemod)`.

     Equivalents: PARI/GP `matimagemod`. *)
  val matimagemod : PariGen.ctx -> args -> PariGen.gen

  (* `matindexrank ctx args` invokes PARI/GP `matindexrank` via `lib/math/linalg` `IntMat / RatMat (matindexrank)`.

     Equivalents: PARI/GP `matindexrank`. *)
  val matindexrank : PariGen.ctx -> args -> PariGen.gen

  (* `matintersect ctx args` invokes PARI/GP `matintersect` via `lib/math/linalg` `IntMat / RatMat (matintersect)`.

     Equivalents: PARI/GP `matintersect`. *)
  val matintersect : PariGen.ctx -> args -> PariGen.gen

  (* `matinverseimage ctx args` invokes PARI/GP `matinverseimage` via `lib/math/linalg` `IntMat / RatMat (matinverseimage)`.

     Equivalents: PARI/GP `matinverseimage`. *)
  val matinverseimage : PariGen.ctx -> args -> PariGen.gen

  (* `matinvmod ctx args` invokes PARI/GP `matinvmod` via `lib/math/linalg` `MatCtx (matinvmod)`.

     Equivalents: PARI/GP `matinvmod`. *)
  val matinvmod : PariGen.ctx -> args -> PariGen.gen

  (* `matisdiagonal ctx args` invokes PARI/GP `matisdiagonal` via `lib/math/linalg` `IntMat / RatMat (matisdiagonal)`.

     Equivalents: PARI/GP `matisdiagonal`. *)
  val matisdiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `matker ctx args` invokes PARI/GP `matker` via `lib/math/linalg` `IntMat / RatMat (matker)`.

     Equivalents: PARI/GP `matker`. *)
  val matker : PariGen.ctx -> args -> PariGen.gen

  (* `matkerint ctx args` invokes PARI/GP `matkerint` via `lib/math/linalg` `IntMat / RatMat (matkerint)`.

     Equivalents: PARI/GP `matkerint`. *)
  val matkerint : PariGen.ctx -> args -> PariGen.gen

  (* `matkermod ctx args` invokes PARI/GP `matkermod` via `lib/math/linalg` `MatCtx (matkermod)`.

     Equivalents: PARI/GP `matkermod`. *)
  val matkermod : PariGen.ctx -> args -> PariGen.gen

  (* `matmodhnf ctx args` invokes PARI/GP `matmodhnf` via `lib/math/linalg` `MatCtx (matmodhnf)`.

     Equivalents: PARI/GP `matmodhnf`. *)
  val matmodhnf : PariGen.ctx -> args -> PariGen.gen

  (* `matmuldiagonal ctx args` invokes PARI/GP `matmuldiagonal` via `lib/math/linalg` `IntMat / RatMat (matmuldiagonal)`.

     Equivalents: PARI/GP `matmuldiagonal`. *)
  val matmuldiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `matmultodiagonal ctx args` invokes PARI/GP `matmultodiagonal` via `lib/math/linalg` `IntMat / RatMat (matmultodiagonal)`.

     Equivalents: PARI/GP `matmultodiagonal`. *)
  val matmultodiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `matpascal ctx args` invokes PARI/GP `matpascal` via `lib/math/linalg` `IntMat / RatMat (matpascal)`.

     Equivalents: PARI/GP `matpascal`. *)
  val matpascal : PariGen.ctx -> args -> PariGen.gen

  (* `matpermanent ctx args` invokes PARI/GP `matpermanent` via `lib/math/linalg` `IntMat / RatMat (matpermanent)`.

     Equivalents: PARI/GP `matpermanent`. *)
  val matpermanent : PariGen.ctx -> args -> PariGen.gen

  (* `matqr ctx args` invokes PARI/GP `matqr` via `lib/math/linalg` `QuadForm (matqr)`.

     Equivalents: PARI/GP `matqr`. *)
  val matqr : PariGen.ctx -> args -> PariGen.gen

  (* `matrank ctx args` invokes PARI/GP `matrank` via `lib/math/linalg` `IntMat / RatMat (matrank)`.

     Equivalents: PARI/GP `matrank`. *)
  val matrank : PariGen.ctx -> args -> PariGen.gen

  (* `matreduce ctx args` invokes PARI/GP `matreduce` via `lib/math/linalg` `MatCtx (matreduce)`.

     Equivalents: PARI/GP `matreduce`. *)
  val matreduce : PariGen.ctx -> args -> PariGen.gen

  (* `matrix ctx args` invokes PARI/GP `matrix` via `lib/math/linalg` `IntMat / RatMat / MatCtx (matrix)`.

     Equivalents: PARI/GP `matrix`. *)
  val matrix : PariGen.ctx -> args -> PariGen.gen

  (* `matrixqz ctx args` invokes PARI/GP `matrixqz` via `lib/math/linalg` `IntMat / RatMat (matrixqz)`.

     Equivalents: PARI/GP `matrixqz`. *)
  val matrixqz : PariGen.ctx -> args -> PariGen.gen

  (* `matsize ctx args` invokes PARI/GP `matsize` via `lib/math/linalg` `IntMat / RatMat (matsize)`.

     Equivalents: PARI/GP `matsize`. *)
  val matsize : PariGen.ctx -> args -> PariGen.gen

  (* `matsnf ctx args` invokes PARI/GP `matsnf` via `lib/math/linalg` `IntMat / RatMat (matsnf)`.

     Equivalents: PARI/GP `matsnf`. *)
  val matsnf : PariGen.ctx -> args -> PariGen.gen

  (* `matsolve ctx args` invokes PARI/GP `matsolve` via `lib/math/linalg` `IntMat / RatMat (matsolve)`.

     Equivalents: PARI/GP `matsolve`. *)
  val matsolve : PariGen.ctx -> args -> PariGen.gen

  (* `matsolvemod ctx args` invokes PARI/GP `matsolvemod` via `lib/math/linalg` `MatCtx (matsolvemod)`.

     Equivalents: PARI/GP `matsolvemod`. *)
  val matsolvemod : PariGen.ctx -> args -> PariGen.gen

  (* `matsupplement ctx args` invokes PARI/GP `matsupplement` via `lib/math/linalg` `IntMat / RatMat (matsupplement)`.

     Equivalents: PARI/GP `matsupplement`. *)
  val matsupplement : PariGen.ctx -> args -> PariGen.gen

  (* `mattranspose ctx args` invokes PARI/GP `mattranspose` via `lib/math/linalg` `IntMat / RatMat (mattranspose)`.

     Equivalents: PARI/GP `mattranspose`. *)
  val mattranspose : PariGen.ctx -> args -> PariGen.gen

  (* `minpoly ctx args` invokes PARI/GP `minpoly` via `lib/math/linalg` `IntMat / RatMat (minpoly)`.

     Equivalents: PARI/GP `minpoly`. *)
  val minpoly : PariGen.ctx -> args -> PariGen.gen

  (* `norml2 ctx args` invokes PARI/GP `norml2` via `lib/math/linalg` `QuadForm (norml2)`.

     Equivalents: PARI/GP `norml2`. *)
  val norml2 : PariGen.ctx -> args -> PariGen.gen

  (* `normlp ctx args` invokes PARI/GP `normlp` via `lib/math/linalg` `QuadForm (normlp)`.

     Equivalents: PARI/GP `normlp`. *)
  val normlp : PariGen.ctx -> args -> PariGen.gen

  (* `powers ctx args` invokes PARI/GP `powers` via `lib/math/linalg` `IntMat / RatMat / MatCtx (powers)`.

     Equivalents: PARI/GP `powers`. *)
  val powers : PariGen.ctx -> args -> PariGen.gen

  (* `qfauto ctx args` invokes PARI/GP `qfauto` via `lib/math/linalg` `Lattice (qfauto)`.

     Equivalents: PARI/GP `qfauto`. *)
  val qfauto : PariGen.ctx -> args -> PariGen.gen

  (* `qfautoexport ctx args` invokes PARI/GP `qfautoexport` via `lib/math/linalg` `Lattice (qfautoexport)`.

     Equivalents: PARI/GP `qfautoexport`. *)
  val qfautoexport : PariGen.ctx -> args -> PariGen.gen

  (* `qfbil ctx args` invokes PARI/GP `qfbil` via `lib/math/linalg` `QuadForm (qfbil)`.

     Equivalents: PARI/GP `qfbil`. *)
  val qfbil : PariGen.ctx -> args -> PariGen.gen

  (* `qfcholesky ctx args` invokes PARI/GP `qfcholesky` via `lib/math/linalg` `QuadForm (qfcholesky)`.

     Equivalents: PARI/GP `qfcholesky`. *)
  val qfcholesky : PariGen.ctx -> args -> PariGen.gen

  (* `qfcvp ctx args` invokes PARI/GP `qfcvp` via `lib/math/linalg` `Lattice (qfcvp)`.

     Equivalents: PARI/GP `qfcvp`. *)
  val qfcvp : PariGen.ctx -> args -> PariGen.gen

  (* `qfeval ctx args` invokes PARI/GP `qfeval` via `lib/math/linalg` `QuadForm (qfeval)`.

     Equivalents: PARI/GP `qfeval`. *)
  val qfeval : PariGen.ctx -> args -> PariGen.gen

  (* `qfgaussred ctx args` invokes PARI/GP `qfgaussred` via `lib/math/linalg` `QuadForm (qfgaussred)`.

     Equivalents: PARI/GP `qfgaussred`. *)
  val qfgaussred : PariGen.ctx -> args -> PariGen.gen

  (* `qfisom ctx args` invokes PARI/GP `qfisom` via `lib/math/linalg` `Lattice (qfisom)`.

     Equivalents: PARI/GP `qfisom`. *)
  val qfisom : PariGen.ctx -> args -> PariGen.gen

  (* `qfisominit ctx args` invokes PARI/GP `qfisominit` via `lib/math/linalg` `Lattice (qfisominit)`.

     Equivalents: PARI/GP `qfisominit`. *)
  val qfisominit : PariGen.ctx -> args -> PariGen.gen

  (* `qfjacobi ctx args` invokes PARI/GP `qfjacobi` via `lib/math/linalg` `QuadForm (qfjacobi)`.

     Equivalents: PARI/GP `qfjacobi`. *)
  val qfjacobi : PariGen.ctx -> args -> PariGen.gen

  (* `qflll ctx args` invokes PARI/GP `qflll` via `lib/math/linalg` `Lattice (qflll)`.

     Equivalents: PARI/GP `qflll`. *)
  val qflll : PariGen.ctx -> args -> PariGen.gen

  (* `qflllgram ctx args` invokes PARI/GP `qflllgram` via `lib/math/linalg` `Lattice (qflllgram)`.

     Equivalents: PARI/GP `qflllgram`. *)
  val qflllgram : PariGen.ctx -> args -> PariGen.gen

  (* `qfminim ctx args` invokes PARI/GP `qfminim` via `lib/math/linalg` `Lattice (qfminim)`.

     Equivalents: PARI/GP `qfminim`. *)
  val qfminim : PariGen.ctx -> args -> PariGen.gen

  (* `qfminimize ctx args` invokes PARI/GP `qfminimize` via `lib/math/linalg` `QuadForm (qfminimize)`.

     Equivalents: PARI/GP `qfminimize`. *)
  val qfminimize : PariGen.ctx -> args -> PariGen.gen

  (* `qfnorm ctx args` invokes PARI/GP `qfnorm` via `lib/math/linalg` `QuadForm (qfnorm)`.

     Equivalents: PARI/GP `qfnorm`. *)
  val qfnorm : PariGen.ctx -> args -> PariGen.gen

  (* `qforbits ctx args` invokes PARI/GP `qforbits` via `lib/math/linalg` `Lattice (qforbits)`.

     Equivalents: PARI/GP `qforbits`. *)
  val qforbits : PariGen.ctx -> args -> PariGen.gen

  (* `qfparam ctx args` invokes PARI/GP `qfparam` via `lib/math/linalg` `QuadForm (qfparam)`.

     Equivalents: PARI/GP `qfparam`. *)
  val qfparam : PariGen.ctx -> args -> PariGen.gen

  (* `qfperfection ctx args` invokes PARI/GP `qfperfection` via `lib/math/linalg` `Lattice (qfperfection)`.

     Equivalents: PARI/GP `qfperfection`. *)
  val qfperfection : PariGen.ctx -> args -> PariGen.gen

  (* `qfrep ctx args` invokes PARI/GP `qfrep` via `lib/math/linalg` `Lattice (qfrep)`.

     Equivalents: PARI/GP `qfrep`. *)
  val qfrep : PariGen.ctx -> args -> PariGen.gen

  (* `qfsign ctx args` invokes PARI/GP `qfsign` via `lib/math/linalg` `QuadForm (qfsign)`.

     Equivalents: PARI/GP `qfsign`. *)
  val qfsign : PariGen.ctx -> args -> PariGen.gen

  (* `qfsolve ctx args` invokes PARI/GP `qfsolve` via `lib/math/linalg` `QuadForm (qfsolve)`.

     Equivalents: PARI/GP `qfsolve`. *)
  val qfsolve : PariGen.ctx -> args -> PariGen.gen

  (* `setbinop ctx args` invokes PARI/GP `setbinop` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setbinop)`.

     Equivalents: PARI/GP `setbinop`. *)
  val setbinop : PariGen.ctx -> args -> PariGen.gen

  (* `setdelta ctx args` invokes PARI/GP `setdelta` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setdelta)`.

     Equivalents: PARI/GP `setdelta`. *)
  val setdelta : PariGen.ctx -> args -> PariGen.gen

  (* `setintersect ctx args` invokes PARI/GP `setintersect` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setintersect)`.

     Equivalents: PARI/GP `setintersect`. *)
  val setintersect : PariGen.ctx -> args -> PariGen.gen

  (* `setisset ctx args` invokes PARI/GP `setisset` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setisset)`.

     Equivalents: PARI/GP `setisset`. *)
  val setisset : PariGen.ctx -> args -> PariGen.gen

  (* `setminus ctx args` invokes PARI/GP `setminus` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setminus)`.

     Equivalents: PARI/GP `setminus`. *)
  val setminus : PariGen.ctx -> args -> PariGen.gen

  (* `setsearch ctx args` invokes PARI/GP `setsearch` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setsearch)`.

     Equivalents: PARI/GP `setsearch`. *)
  val setsearch : PariGen.ctx -> args -> PariGen.gen

  (* `setunion ctx args` invokes PARI/GP `setunion` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setunion)`.

     Equivalents: PARI/GP `setunion`. *)
  val setunion : PariGen.ctx -> args -> PariGen.gen

  (* `snfrank ctx args` invokes PARI/GP `snfrank` via `lib/math/linalg` `IntMat / RatMat (snfrank)`.

     Equivalents: PARI/GP `snfrank`. *)
  val snfrank : PariGen.ctx -> args -> PariGen.gen

  (* `trace ctx args` invokes PARI/GP `trace` via `lib/math/linalg` `IntMat / RatMat (trace)`.

     Equivalents: PARI/GP `trace`. *)
  val trace : PariGen.ctx -> args -> PariGen.gen

  (* `vecextract ctx args` invokes PARI/GP `vecextract` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecextract)`.

     Equivalents: PARI/GP `vecextract`. *)
  val vecextract : PariGen.ctx -> args -> PariGen.gen

  (* `vecprod ctx args` invokes PARI/GP `vecprod` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecprod)`.

     Equivalents: PARI/GP `vecprod`. *)
  val vecprod : PariGen.ctx -> args -> PariGen.gen

  (* `vecsearch ctx args` invokes PARI/GP `vecsearch` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsearch)`.

     Equivalents: PARI/GP `vecsearch`. *)
  val vecsearch : PariGen.ctx -> args -> PariGen.gen

  (* `vecsort ctx args` invokes PARI/GP `vecsort` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsort)`.

     Equivalents: PARI/GP `vecsort`. *)
  val vecsort : PariGen.ctx -> args -> PariGen.gen

  (* `vecsum ctx args` invokes PARI/GP `vecsum` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsum)`.

     Equivalents: PARI/GP `vecsum`. *)
  val vecsum : PariGen.ctx -> args -> PariGen.gen

  (* `vector ctx args` invokes PARI/GP `vector` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vector)`.

     Equivalents: PARI/GP `vector`. *)
  val vector : PariGen.ctx -> args -> PariGen.gen

  (* `vectorsmall ctx args` invokes PARI/GP `vectorsmall` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vectorsmall)`.

     Equivalents: PARI/GP `vectorsmall`. *)
  val vectorsmall : PariGen.ctx -> args -> PariGen.gen

  (* `vectorv ctx args` invokes PARI/GP `vectorv` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vectorv)`.

     Equivalents: PARI/GP `vectorv`. *)
  val vectorv : PariGen.ctx -> args -> PariGen.gen

  (* ---- Member functions (7 functions) ---- *)

  (* `m_cyc ctx x` extracts PARI/GP member `_.cyc` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.cyc)`.

     Equivalents: PARI/GP `_.cyc`. *)
  val m_cyc : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_gen ctx x` extracts PARI/GP member `_.gen` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.gen)`.

     Equivalents: PARI/GP `_.gen`. *)
  val m_gen : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_group ctx x` extracts PARI/GP member `_.group` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.group)`.

     Equivalents: PARI/GP `_.group`. *)
  val m_group : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_mod ctx x` extracts PARI/GP member `_.mod` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.mod)`.

     Equivalents: PARI/GP `_.mod`. *)
  val m_mod : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_no ctx x` extracts PARI/GP member `_.no` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.no)`.

     Equivalents: PARI/GP `_.no`. *)
  val m_no : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_orders ctx x` extracts PARI/GP member `_.orders` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.orders)`.

     Equivalents: PARI/GP `_.orders`. *)
  val m_orders : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_p ctx x` extracts PARI/GP member `_.p` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.p)`.

     Equivalents: PARI/GP `_.p`. *)
  val m_p : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* ---- Number fields (2 functions) ---- *)

  (* `newtonpoly ctx args` invokes PARI/GP `newtonpoly` via `lib/math/padic` `PadicPoly.newtonPoly`.

     Equivalents: PARI/GP `newtonpoly`. *)
  val newtonpoly : PariGen.ctx -> args -> PariGen.gen

  (* `subgrouplist ctx args` invokes PARI/GP `subgrouplist` via `lib/math/algebra` `AbelianGroup.subgroupList`.

     Equivalents: PARI/GP `subgrouplist`. *)
  val subgrouplist : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number theoretical (67 functions) ---- *)

  (* `addprimes ctx args` invokes PARI/GP `addprimes` via `lib/math/nt` `FactorInt (addprimes)`.

     Equivalents: PARI/GP `addprimes`. *)
  val addprimes : PariGen.ctx -> args -> PariGen.gen

  (* `bigomega ctx args` invokes PARI/GP `bigomega` via `lib/math/nt` `ArithFn (bigomega)`.

     Equivalents: PARI/GP `bigomega`. *)
  val bigomega : PariGen.ctx -> args -> PariGen.gen

  (* `core ctx args` invokes PARI/GP `core` via `lib/math/nt` `ArithFn (core)`.

     Equivalents: PARI/GP `core`. *)
  val core : PariGen.ctx -> args -> PariGen.gen

  (* `coredisc ctx args` invokes PARI/GP `coredisc` via `lib/math/nt` `ArithFn (coredisc)`.

     Equivalents: PARI/GP `coredisc`. *)
  val coredisc : PariGen.ctx -> args -> PariGen.gen

  (* `dirdiv ctx args` invokes PARI/GP `dirdiv` via `lib/math/nt` `ArithFn (dirdiv)`.

     Equivalents: PARI/GP `dirdiv`. *)
  val dirdiv : PariGen.ctx -> args -> PariGen.gen

  (* `direuler ctx args` invokes PARI/GP `direuler` via `lib/math/nt` `ArithFn (direuler)`.

     Equivalents: PARI/GP `direuler`. *)
  val direuler : PariGen.ctx -> args -> PariGen.gen

  (* `dirmul ctx args` invokes PARI/GP `dirmul` via `lib/math/nt` `ArithFn (dirmul)`.

     Equivalents: PARI/GP `dirmul`. *)
  val dirmul : PariGen.ctx -> args -> PariGen.gen

  (* `dirpowerssum ctx args` invokes PARI/GP `dirpowerssum` via `lib/math/nt` `ArithFn (dirpowerssum)`.

     Equivalents: PARI/GP `dirpowerssum`. *)
  val dirpowerssum : PariGen.ctx -> args -> PariGen.gen

  (* `divisors ctx args` invokes PARI/GP `divisors` via `lib/math/nt` `FactorInt (divisors)`.

     Equivalents: PARI/GP `divisors`. *)
  val divisors : PariGen.ctx -> args -> PariGen.gen

  (* `divisorslenstra ctx args` invokes PARI/GP `divisorslenstra` via `lib/math/nt` `FactorInt (divisorslenstra)`.

     Equivalents: PARI/GP `divisorslenstra`. *)
  val divisorslenstra : PariGen.ctx -> args -> PariGen.gen

  (* `eulerphi ctx args` invokes PARI/GP `eulerphi` via `lib/math/nt` `ArithFn (eulerphi)`.

     Equivalents: PARI/GP `eulerphi`. *)
  val eulerphi : PariGen.ctx -> args -> PariGen.gen

  (* `factor ctx args` invokes PARI/GP `factor` via `lib/math/poly` `PolyCtx / PolyFactor (factor)`.

     Equivalents: PARI/GP `factor`. *)
  val factor : PariGen.ctx -> args -> PariGen.gen

  (* `factorback ctx args` invokes PARI/GP `factorback` via `lib/math/nt` `FactorInt (factorback)`.

     Equivalents: PARI/GP `factorback`. *)
  val factorback : PariGen.ctx -> args -> PariGen.gen

  (* `factorcantor ctx args` invokes PARI/GP `factorcantor` via `lib/math/poly` `PolyCtx / PolyFactor (factorcantor)`.

     Equivalents: PARI/GP `factorcantor`. *)
  val factorcantor : PariGen.ctx -> args -> PariGen.gen

  (* `factorff ctx args` invokes PARI/GP `factorff` via `lib/math/poly` `PolyCtx / PolyFactor (factorff)`.

     Equivalents: PARI/GP `factorff`. *)
  val factorff : PariGen.ctx -> args -> PariGen.gen

  (* `factorial ctx args` invokes PARI/GP `factorial` via `lib/math/nt` `Comb.factorial`.

     Equivalents: PARI/GP `factorial`. *)
  val factorial : PariGen.ctx -> args -> PariGen.gen

  (* `factorint ctx args` invokes PARI/GP `factorint` via `lib/math/nt` `FactorInt (factorint)`.

     Equivalents: PARI/GP `factorint`. *)
  val factorint : PariGen.ctx -> args -> PariGen.gen

  (* `factormod ctx args` invokes PARI/GP `factormod` via `lib/math/poly` `PolyCtx / PolyFactor (factormod)`.

     Equivalents: PARI/GP `factormod`. *)
  val factormod : PariGen.ctx -> args -> PariGen.gen

  (* `factormodDDF ctx args` invokes PARI/GP `factormodDDF` via `lib/math/poly` `PolyCtx / PolyFactor (factormodDDF)`.

     Equivalents: PARI/GP `factormodDDF`. *)
  val factormodDDF : PariGen.ctx -> args -> PariGen.gen

  (* `factormodSQF ctx args` invokes PARI/GP `factormodSQF` via `lib/math/poly` `PolyCtx / PolyFactor (factormodSQF)`.

     Equivalents: PARI/GP `factormodSQF`. *)
  val factormodSQF : PariGen.ctx -> args -> PariGen.gen

  (* `factormodcyclo ctx args` invokes PARI/GP `factormodcyclo` via `lib/math/poly` `PolyCtx / PolyFactor (factormodcyclo)`.

     Equivalents: PARI/GP `factormodcyclo`. *)
  val factormodcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `ffcompomap ctx args` invokes PARI/GP `ffcompomap` via `lib/math/algebra` `FiniteField (ffcompomap)`.

     Equivalents: PARI/GP `ffcompomap`. *)
  val ffcompomap : PariGen.ctx -> args -> PariGen.gen

  (* `ffembed ctx args` invokes PARI/GP `ffembed` via `lib/math/algebra` `FiniteField (ffembed)`.

     Equivalents: PARI/GP `ffembed`. *)
  val ffembed : PariGen.ctx -> args -> PariGen.gen

  (* `ffextend ctx args` invokes PARI/GP `ffextend` via `lib/math/algebra` `FiniteField (ffextend)`.

     Equivalents: PARI/GP `ffextend`. *)
  val ffextend : PariGen.ctx -> args -> PariGen.gen

  (* `fffrobenius ctx args` invokes PARI/GP `fffrobenius` via `lib/math/algebra` `FiniteField (fffrobenius)`.

     Equivalents: PARI/GP `fffrobenius`. *)
  val fffrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `ffgen ctx args` invokes PARI/GP `ffgen` via `lib/math/algebra` `FiniteField (ffgen)`.

     Equivalents: PARI/GP `ffgen`. *)
  val ffgen : PariGen.ctx -> args -> PariGen.gen

  (* `ffinit ctx args` invokes PARI/GP `ffinit` via `lib/math/algebra` `FiniteField (ffinit)`.

     Equivalents: PARI/GP `ffinit`. *)
  val ffinit : PariGen.ctx -> args -> PariGen.gen

  (* `ffinvmap ctx args` invokes PARI/GP `ffinvmap` via `lib/math/algebra` `FiniteField (ffinvmap)`.

     Equivalents: PARI/GP `ffinvmap`. *)
  val ffinvmap : PariGen.ctx -> args -> PariGen.gen

  (* `fflog ctx args` invokes PARI/GP `fflog` via `lib/math/algebra` `FiniteField (fflog)`.

     Equivalents: PARI/GP `fflog`. *)
  val fflog : PariGen.ctx -> args -> PariGen.gen

  (* `ffmap ctx args` invokes PARI/GP `ffmap` via `lib/math/algebra` `FiniteField (ffmap)`.

     Equivalents: PARI/GP `ffmap`. *)
  val ffmap : PariGen.ctx -> args -> PariGen.gen

  (* `ffmaprel ctx args` invokes PARI/GP `ffmaprel` via `lib/math/algebra` `FiniteField (ffmaprel)`.

     Equivalents: PARI/GP `ffmaprel`. *)
  val ffmaprel : PariGen.ctx -> args -> PariGen.gen

  (* `ffnbirred ctx args` invokes PARI/GP `ffnbirred` via `lib/math/algebra` `FiniteField (ffnbirred)`.

     Equivalents: PARI/GP `ffnbirred`. *)
  val ffnbirred : PariGen.ctx -> args -> PariGen.gen

  (* `fforder ctx args` invokes PARI/GP `fforder` via `lib/math/algebra` `FiniteField (fforder)`.

     Equivalents: PARI/GP `fforder`. *)
  val fforder : PariGen.ctx -> args -> PariGen.gen

  (* `ffprimroot ctx args` invokes PARI/GP `ffprimroot` via `lib/math/algebra` `FiniteField (ffprimroot)`.

     Equivalents: PARI/GP `ffprimroot`. *)
  val ffprimroot : PariGen.ctx -> args -> PariGen.gen

  (* `hilbert ctx args` invokes PARI/GP `hilbert` via `lib/math/nt` `ArithFn (hilbert)`.

     Equivalents: PARI/GP `hilbert`. *)
  val hilbert : PariGen.ctx -> args -> PariGen.gen

  (* `isfundamental ctx args` invokes PARI/GP `isfundamental` via `lib/math/nt` `ArithFn (isfundamental)`.

     Equivalents: PARI/GP `isfundamental`. *)
  val isfundamental : PariGen.ctx -> args -> PariGen.gen

  (* `ispolygonal ctx args` invokes PARI/GP `ispolygonal` via `lib/math/algebra` `MathBits (ispolygonal)`.

     Equivalents: PARI/GP `ispolygonal`. *)
  val ispolygonal : PariGen.ctx -> args -> PariGen.gen

  (* `ispower ctx args` invokes PARI/GP `ispower` via `lib/math/algebra` `MathBits (ispower)`.

     Equivalents: PARI/GP `ispower`. *)
  val ispower : PariGen.ctx -> args -> PariGen.gen

  (* `ispowerful ctx args` invokes PARI/GP `ispowerful` via `lib/math/nt` `ArithFn (ispowerful)`.

     Equivalents: PARI/GP `ispowerful`. *)
  val ispowerful : PariGen.ctx -> args -> PariGen.gen

  (* `isprime ctx args` invokes PARI/GP `isprime` via `lib/math/nt` `Prime (isprime)`.

     Equivalents: PARI/GP `isprime`. *)
  val isprime : PariGen.ctx -> args -> PariGen.gen

  (* `isprimepower ctx args` invokes PARI/GP `isprimepower` via `lib/math/nt` `Prime (isprimepower)`.

     Equivalents: PARI/GP `isprimepower`. *)
  val isprimepower : PariGen.ctx -> args -> PariGen.gen

  (* `ispseudoprime ctx args` invokes PARI/GP `ispseudoprime` via `lib/math/nt` `Prime (ispseudoprime)`.

     Equivalents: PARI/GP `ispseudoprime`. *)
  val ispseudoprime : PariGen.ctx -> args -> PariGen.gen

  (* `ispseudoprimepower ctx args` invokes PARI/GP `ispseudoprimepower` via `lib/math/nt` `Prime (ispseudoprimepower)`.

     Equivalents: PARI/GP `ispseudoprimepower`. *)
  val ispseudoprimepower : PariGen.ctx -> args -> PariGen.gen

  (* `issquare ctx args` invokes PARI/GP `issquare` via `lib/math/algebra` `MathBits (issquare)`.

     Equivalents: PARI/GP `issquare`. *)
  val issquare : PariGen.ctx -> args -> PariGen.gen

  (* `issquarefree ctx args` invokes PARI/GP `issquarefree` via `lib/math/nt` `ArithFn (issquarefree)`.

     Equivalents: PARI/GP `issquarefree`. *)
  val issquarefree : PariGen.ctx -> args -> PariGen.gen

  (* `istotient ctx args` invokes PARI/GP `istotient` via `lib/math/nt` `ArithFn (istotient)`.

     Equivalents: PARI/GP `istotient`. *)
  val istotient : PariGen.ctx -> args -> PariGen.gen

  (* `logint ctx args` invokes PARI/GP `logint` via `lib/math/algebra` `MathBits (logint)`.

     Equivalents: PARI/GP `logint`. *)
  val logint : PariGen.ctx -> args -> PariGen.gen

  (* `moebius ctx args` invokes PARI/GP `moebius` via `lib/math/nt` `ArithFn (moebius)`.

     Equivalents: PARI/GP `moebius`. *)
  val moebius : PariGen.ctx -> args -> PariGen.gen

  (* `nextprime ctx args` invokes PARI/GP `nextprime` via `lib/math/nt` `Prime (nextprime)`.

     Equivalents: PARI/GP `nextprime`. *)
  val nextprime : PariGen.ctx -> args -> PariGen.gen

  (* `numdiv ctx args` invokes PARI/GP `numdiv` via `lib/math/nt` `ArithFn (numdiv)`.

     Equivalents: PARI/GP `numdiv`. *)
  val numdiv : PariGen.ctx -> args -> PariGen.gen

  (* `omega ctx args` invokes PARI/GP `omega` via `lib/math/nt` `ArithFn (omega)`.

     Equivalents: PARI/GP `omega`. *)
  val omega : PariGen.ctx -> args -> PariGen.gen

  (* `precprime ctx args` invokes PARI/GP `precprime` via `lib/math/nt` `Prime (precprime)`.

     Equivalents: PARI/GP `precprime`. *)
  val precprime : PariGen.ctx -> args -> PariGen.gen

  (* `prime ctx args` invokes PARI/GP `prime` via `lib/math/nt` `Prime (prime)`.

     Equivalents: PARI/GP `prime`. *)
  val prime : PariGen.ctx -> args -> PariGen.gen

  (* `primecert ctx args` invokes PARI/GP `primecert` via `lib/math/nt` `Prime (primecert)`.

     Equivalents: PARI/GP `primecert`. *)
  val primecert : PariGen.ctx -> args -> PariGen.gen

  (* `primecertexport ctx args` invokes PARI/GP `primecertexport` via `lib/math/nt` `Prime (primecertexport)`.

     Equivalents: PARI/GP `primecertexport`. *)
  val primecertexport : PariGen.ctx -> args -> PariGen.gen

  (* `primecertisvalid ctx args` invokes PARI/GP `primecertisvalid` via `lib/math/nt` `Prime (primecertisvalid)`.

     Equivalents: PARI/GP `primecertisvalid`. *)
  val primecertisvalid : PariGen.ctx -> args -> PariGen.gen

  (* `primeisregular ctx args` invokes PARI/GP `primeisregular` via `lib/math/nt` `Prime (primeisregular)`.

     Equivalents: PARI/GP `primeisregular`. *)
  val primeisregular : PariGen.ctx -> args -> PariGen.gen

  (* `primepi ctx args` invokes PARI/GP `primepi` via `lib/math/nt` `Prime (primepi)`.

     Equivalents: PARI/GP `primepi`. *)
  val primepi : PariGen.ctx -> args -> PariGen.gen

  (* `primes ctx args` invokes PARI/GP `primes` via `lib/math/nt` `Prime (primes)`.

     Equivalents: PARI/GP `primes`. *)
  val primes : PariGen.ctx -> args -> PariGen.gen

  (* `ramanujantau ctx args` invokes PARI/GP `ramanujantau` via `lib/math/nt` `ArithFn (ramanujantau)`.

     Equivalents: PARI/GP `ramanujantau`. *)
  val ramanujantau : PariGen.ctx -> args -> PariGen.gen

  (* `randomprime ctx args` invokes PARI/GP `randomprime` via `lib/math/nt` `Prime (randomprime)`.

     Equivalents: PARI/GP `randomprime`. *)
  val randomprime : PariGen.ctx -> args -> PariGen.gen

  (* `removeprimes ctx args` invokes PARI/GP `removeprimes` via `lib/math/nt` `FactorInt (removeprimes)`.

     Equivalents: PARI/GP `removeprimes`. *)
  val removeprimes : PariGen.ctx -> args -> PariGen.gen

  (* `sigma ctx args` invokes PARI/GP `sigma` via `lib/math/nt` `ArithFn (sigma)`.

     Equivalents: PARI/GP `sigma`. *)
  val sigma : PariGen.ctx -> args -> PariGen.gen

  (* `sqrtint ctx args` invokes PARI/GP `sqrtint` via `lib/math/algebra` `MathBits (sqrtint)`.

     Equivalents: PARI/GP `sqrtint`. *)
  val sqrtint : PariGen.ctx -> args -> PariGen.gen

  (* `sqrtnint ctx args` invokes PARI/GP `sqrtnint` via `lib/math/algebra` `MathBits (sqrtnint)`.

     Equivalents: PARI/GP `sqrtnint`. *)
  val sqrtnint : PariGen.ctx -> args -> PariGen.gen

  (* `sumdedekind ctx args` invokes PARI/GP `sumdedekind` via `lib/math/nt` `ArithFn (sumdedekind)`.

     Equivalents: PARI/GP `sumdedekind`. *)
  val sumdedekind : PariGen.ctx -> args -> PariGen.gen

  (* `sumdigits ctx args` invokes PARI/GP `sumdigits` via `lib/math/algebra` `MathBits (sumdigits)`.

     Equivalents: PARI/GP `sumdigits`. *)
  val sumdigits : PariGen.ctx -> args -> PariGen.gen

  (* ---- Operators (21 functions) ---- *)

  (* `bestappr ctx args` invokes PARI/GP `bestappr` via `lib/math/poly` `PolyFactor (bestappr)`.

     Equivalents: PARI/GP `bestappr`. *)
  val bestappr : PariGen.ctx -> args -> PariGen.gen

  (* `bestapprPade ctx args` invokes PARI/GP `bestapprPade` via `lib/math/poly` `PolyFactor (bestapprPade)`.

     Equivalents: PARI/GP `bestapprPade`. *)
  val bestapprPade : PariGen.ctx -> args -> PariGen.gen

  (* `bezout ctx args` invokes PARI/GP `bezout` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (bezout)`.

     Equivalents: PARI/GP `bezout`. *)
  val bezout : PariGen.ctx -> args -> PariGen.gen

  (* `chinese ctx args` invokes PARI/GP `chinese` via `lib/math/algebra` `Zn.chinese`.

     Equivalents: PARI/GP `chinese`. *)
  val chinese : PariGen.ctx -> args -> PariGen.gen

  (* `cmp ctx args` invokes PARI/GP `cmp` via `lib/math/algebra` `MathAlg / RingCtx (cmp)`.

     Equivalents: PARI/GP `cmp`. *)
  val cmp : PariGen.ctx -> args -> PariGen.gen

  (* `content ctx args` invokes PARI/GP `content` via `lib/math/poly` `IntPoly.content`.

     Equivalents: PARI/GP `content`. *)
  val content : PariGen.ctx -> args -> PariGen.gen

  (* `contfrac ctx args` invokes PARI/GP `contfrac` via `lib/math/poly` `PolyFactor (contfrac)`.

     Equivalents: PARI/GP `contfrac`. *)
  val contfrac : PariGen.ctx -> args -> PariGen.gen

  (* `contfracpnqn ctx args` invokes PARI/GP `contfracpnqn` via `lib/math/poly` `PolyFactor (contfracpnqn)`.

     Equivalents: PARI/GP `contfracpnqn`. *)
  val contfracpnqn : PariGen.ctx -> args -> PariGen.gen

  (* `divrem ctx args` invokes PARI/GP `divrem` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (divrem)`.

     Equivalents: PARI/GP `divrem`. *)
  val divrem : PariGen.ctx -> args -> PariGen.gen

  (* `gcd ctx args` invokes PARI/GP `gcd` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (gcd)`.

     Equivalents: PARI/GP `gcd`. *)
  val gcd : PariGen.ctx -> args -> PariGen.gen

  (* `gcdext ctx args` invokes PARI/GP `gcdext` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (gcdext)`.

     Equivalents: PARI/GP `gcdext`. *)
  val gcdext : PariGen.ctx -> args -> PariGen.gen

  (* `halfgcd ctx args` invokes PARI/GP `halfgcd` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (halfgcd)`.

     Equivalents: PARI/GP `halfgcd`. *)
  val halfgcd : PariGen.ctx -> args -> PariGen.gen

  (* `lcm ctx args` invokes PARI/GP `lcm` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (lcm)`.

     Equivalents: PARI/GP `lcm`. *)
  val lcm : PariGen.ctx -> args -> PariGen.gen

  (* `lex ctx args` invokes PARI/GP `lex` via `lib/math/algebra` `MathAlg / RingCtx (lex)`.

     Equivalents: PARI/GP `lex`. *)
  val lex : PariGen.ctx -> args -> PariGen.gen

  (* `max ctx args` invokes PARI/GP `max` via `lib/math/algebra` `MathAlg / RingCtx (max)`.

     Equivalents: PARI/GP `max`. *)
  val max : PariGen.ctx -> args -> PariGen.gen

  (* `min ctx args` invokes PARI/GP `min` via `lib/math/algebra` `MathAlg / RingCtx (min)`.

     Equivalents: PARI/GP `min`. *)
  val min : PariGen.ctx -> args -> PariGen.gen

  (* `shift ctx args` invokes PARI/GP `shift` via `lib/math/algebra` `MathBits (shift)`.

     Equivalents: PARI/GP `shift`. *)
  val shift : PariGen.ctx -> args -> PariGen.gen

  (* `shiftmul ctx args` invokes PARI/GP `shiftmul` via `lib/math/algebra` `MathBits (shiftmul)`.

     Equivalents: PARI/GP `shiftmul`. *)
  val shiftmul : PariGen.ctx -> args -> PariGen.gen

  (* `sign ctx args` invokes PARI/GP `sign` via `lib/math/algebra` `MathAlg / RingCtx (sign)`.

     Equivalents: PARI/GP `sign`. *)
  val sign : PariGen.ctx -> args -> PariGen.gen

  (* `vecmax ctx args` invokes PARI/GP `vecmax` via `lib/math/algebra` `MathAlg / RingCtx (vecmax)`.

     Equivalents: PARI/GP `vecmax`. *)
  val vecmax : PariGen.ctx -> args -> PariGen.gen

  (* `vecmin ctx args` invokes PARI/GP `vecmin` via `lib/math/algebra` `MathAlg / RingCtx (vecmin)`.

     Equivalents: PARI/GP `vecmin`. *)
  val vecmin : PariGen.ctx -> args -> PariGen.gen

  (* ---- Polynomials (63 functions) ---- *)

  (* `O ctx args` invokes PARI/GP `O(_^_)` via `lib/math/poly` `PowerSeries (O)`.

     Equivalents: PARI/GP `O(_^_)`. *)
  val O : PariGen.ctx -> args -> PariGen.gen

  (* `bezoutres ctx args` invokes PARI/GP `bezoutres` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (bezoutres)`.

     Equivalents: PARI/GP `bezoutres`. *)
  val bezoutres : PariGen.ctx -> args -> PariGen.gen

  (* `deriv ctx args` invokes PARI/GP `deriv` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (deriv)`.

     Equivalents: PARI/GP `deriv`. *)
  val deriv : PariGen.ctx -> args -> PariGen.gen

  (* `derivn ctx args` invokes PARI/GP `derivn` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (derivn)`.

     Equivalents: PARI/GP `derivn`. *)
  val derivn : PariGen.ctx -> args -> PariGen.gen

  (* `diffop ctx args` invokes PARI/GP `diffop` via `lib/math/poly` `MPoly (diffop)`.

     Equivalents: PARI/GP `diffop`. *)
  val diffop : PariGen.ctx -> args -> PariGen.gen

  (* `eval ctx args` invokes PARI/GP `eval` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (eval)`.

     Equivalents: PARI/GP `eval`. *)
  val eval : PariGen.ctx -> args -> PariGen.gen

  (* `factorpadic ctx args` invokes PARI/GP `factorpadic` via `lib/math/padic` `PadicPoly (factorpadic)`.

     Equivalents: PARI/GP `factorpadic`. *)
  val factorpadic : PariGen.ctx -> args -> PariGen.gen

  (* `fft ctx args` invokes PARI/GP `fft` via `lib/math/poly` `PolyCtx (fft)`.

     Equivalents: PARI/GP `fft`. *)
  val fft : PariGen.ctx -> args -> PariGen.gen

  (* `fftinv ctx args` invokes PARI/GP `fftinv` via `lib/math/poly` `PolyCtx (fftinv)`.

     Equivalents: PARI/GP `fftinv`. *)
  val fftinv : PariGen.ctx -> args -> PariGen.gen

  (* `intformal ctx args` invokes PARI/GP `intformal` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (intformal)`.

     Equivalents: PARI/GP `intformal`. *)
  val intformal : PariGen.ctx -> args -> PariGen.gen

  (* `padicappr ctx args` invokes PARI/GP `padicappr` via `lib/math/padic` `PadicPoly (padicappr)`.

     Equivalents: PARI/GP `padicappr`. *)
  val padicappr : PariGen.ctx -> args -> PariGen.gen

  (* `padicfields ctx args` invokes PARI/GP `padicfields` via `lib/math/padic` `PadicPoly (padicfields)`.

     Equivalents: PARI/GP `padicfields`. *)
  val padicfields : PariGen.ctx -> args -> PariGen.gen

  (* `polchebyshev ctx args` invokes PARI/GP `polchebyshev` via `lib/math/poly` `SpecialPoly (polchebyshev)`.

     Equivalents: PARI/GP `polchebyshev`. *)
  val polchebyshev : PariGen.ctx -> args -> PariGen.gen

  (* `polclass ctx args` invokes PARI/GP `polclass` via `lib/math/poly` `SpecialPoly (polclass)`.

     Equivalents: PARI/GP `polclass`. *)
  val polclass : PariGen.ctx -> args -> PariGen.gen

  (* `polcoef ctx args` invokes PARI/GP `polcoef` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polcoef)`.

     Equivalents: PARI/GP `polcoef`. *)
  val polcoef : PariGen.ctx -> args -> PariGen.gen

  (* `polcoeff ctx args` invokes PARI/GP `polcoeff` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polcoeff)`.

     Equivalents: PARI/GP `polcoeff`. *)
  val polcoeff : PariGen.ctx -> args -> PariGen.gen

  (* `polcyclo ctx args` invokes PARI/GP `polcyclo` via `lib/math/poly` `SpecialPoly (polcyclo)`.

     Equivalents: PARI/GP `polcyclo`. *)
  val polcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `polcyclofactors ctx args` invokes PARI/GP `polcyclofactors` via `lib/math/poly` `SpecialPoly (polcyclofactors)`.

     Equivalents: PARI/GP `polcyclofactors`. *)
  val polcyclofactors : PariGen.ctx -> args -> PariGen.gen

  (* `poldegree ctx args` invokes PARI/GP `poldegree` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldegree)`.

     Equivalents: PARI/GP `poldegree`. *)
  val poldegree : PariGen.ctx -> args -> PariGen.gen

  (* `poldisc ctx args` invokes PARI/GP `poldisc` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldisc)`.

     Equivalents: PARI/GP `poldisc`. *)
  val poldisc : PariGen.ctx -> args -> PariGen.gen

  (* `poldiscfactors ctx args` invokes PARI/GP `poldiscfactors` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldiscfactors)`.

     Equivalents: PARI/GP `poldiscfactors`. *)
  val poldiscfactors : PariGen.ctx -> args -> PariGen.gen

  (* `poldiscreduced ctx args` invokes PARI/GP `poldiscreduced` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldiscreduced)`.

     Equivalents: PARI/GP `poldiscreduced`. *)
  val poldiscreduced : PariGen.ctx -> args -> PariGen.gen

  (* `polfromroots ctx args` invokes PARI/GP `polfromroots` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polfromroots)`.

     Equivalents: PARI/GP `polfromroots`. *)
  val polfromroots : PariGen.ctx -> args -> PariGen.gen

  (* `polgraeffe ctx args` invokes PARI/GP `polgraeffe` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polgraeffe)`.

     Equivalents: PARI/GP `polgraeffe`. *)
  val polgraeffe : PariGen.ctx -> args -> PariGen.gen

  (* `polhensellift ctx args` invokes PARI/GP `polhensellift` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polhensellift)`.

     Equivalents: PARI/GP `polhensellift`. *)
  val polhensellift : PariGen.ctx -> args -> PariGen.gen

  (* `polhermite ctx args` invokes PARI/GP `polhermite` via `lib/math/poly` `SpecialPoly (polhermite)`.

     Equivalents: PARI/GP `polhermite`. *)
  val polhermite : PariGen.ctx -> args -> PariGen.gen

  (* `polinterpolate ctx args` invokes PARI/GP `polinterpolate` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polinterpolate)`.

     Equivalents: PARI/GP `polinterpolate`. *)
  val polinterpolate : PariGen.ctx -> args -> PariGen.gen

  (* `polisclass ctx args` invokes PARI/GP `polisclass` via `lib/math/poly` `SpecialPoly (polisclass)`.

     Equivalents: PARI/GP `polisclass`. *)
  val polisclass : PariGen.ctx -> args -> PariGen.gen

  (* `poliscyclo ctx args` invokes PARI/GP `poliscyclo` via `lib/math/poly` `SpecialPoly (poliscyclo)`.

     Equivalents: PARI/GP `poliscyclo`. *)
  val poliscyclo : PariGen.ctx -> args -> PariGen.gen

  (* `poliscycloprod ctx args` invokes PARI/GP `poliscycloprod` via `lib/math/poly` `SpecialPoly (poliscycloprod)`.

     Equivalents: PARI/GP `poliscycloprod`. *)
  val poliscycloprod : PariGen.ctx -> args -> PariGen.gen

  (* `polisirreducible ctx args` invokes PARI/GP `polisirreducible` via `lib/math/poly` `PolyFactor (polisirreducible)`.

     Equivalents: PARI/GP `polisirreducible`. *)
  val polisirreducible : PariGen.ctx -> args -> PariGen.gen

  (* `pollaguerre ctx args` invokes PARI/GP `pollaguerre` via `lib/math/poly` `SpecialPoly (pollaguerre)`.

     Equivalents: PARI/GP `pollaguerre`. *)
  val pollaguerre : PariGen.ctx -> args -> PariGen.gen

  (* `pollead ctx args` invokes PARI/GP `pollead` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (pollead)`.

     Equivalents: PARI/GP `pollead`. *)
  val pollead : PariGen.ctx -> args -> PariGen.gen

  (* `pollegendre ctx args` invokes PARI/GP `pollegendre` via `lib/math/poly` `SpecialPoly (pollegendre)`.

     Equivalents: PARI/GP `pollegendre`. *)
  val pollegendre : PariGen.ctx -> args -> PariGen.gen

  (* `polmodular ctx args` invokes PARI/GP `polmodular` via `lib/math/poly` `SpecialPoly (polmodular)`.

     Equivalents: PARI/GP `polmodular`. *)
  val polmodular : PariGen.ctx -> args -> PariGen.gen

  (* `polrecip ctx args` invokes PARI/GP `polrecip` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polrecip)`.

     Equivalents: PARI/GP `polrecip`. *)
  val polrecip : PariGen.ctx -> args -> PariGen.gen

  (* `polresultant ctx args` invokes PARI/GP `polresultant` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polresultant)`.

     Equivalents: PARI/GP `polresultant`. *)
  val polresultant : PariGen.ctx -> args -> PariGen.gen

  (* `polresultantext ctx args` invokes PARI/GP `polresultantext` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polresultantext)`.

     Equivalents: PARI/GP `polresultantext`. *)
  val polresultantext : PariGen.ctx -> args -> PariGen.gen

  (* `polroots ctx args` invokes PARI/GP `polroots` via `lib/math/poly` `PolyFactor (polroots)`.

     Equivalents: PARI/GP `polroots`. *)
  val polroots : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsbound ctx args` invokes PARI/GP `polrootsbound` via `lib/math/poly` `PolyFactor (polrootsbound)`.

     Equivalents: PARI/GP `polrootsbound`. *)
  val polrootsbound : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsff ctx args` invokes PARI/GP `polrootsff` via `lib/math/poly` `PolyCtx (polrootsff)`.

     Equivalents: PARI/GP `polrootsff`. *)
  val polrootsff : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsmod ctx args` invokes PARI/GP `polrootsmod` via `lib/math/poly` `PolyCtx (polrootsmod)`.

     Equivalents: PARI/GP `polrootsmod`. *)
  val polrootsmod : PariGen.ctx -> args -> PariGen.gen

  (* `polrootspadic ctx args` invokes PARI/GP `polrootspadic` via `lib/math/padic` `PadicPoly (polrootspadic)`.

     Equivalents: PARI/GP `polrootspadic`. *)
  val polrootspadic : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsreal ctx args` invokes PARI/GP `polrootsreal` via `lib/math/poly` `PolyFactor (polrootsreal)`.

     Equivalents: PARI/GP `polrootsreal`. *)
  val polrootsreal : PariGen.ctx -> args -> PariGen.gen

  (* `polsturm ctx args` invokes PARI/GP `polsturm` via `lib/math/poly` `PolyFactor (polsturm)`.

     Equivalents: PARI/GP `polsturm`. *)
  val polsturm : PariGen.ctx -> args -> PariGen.gen

  (* `polsubcyclo ctx args` invokes PARI/GP `polsubcyclo` via `lib/math/poly` `SpecialPoly (polsubcyclo)`.

     Equivalents: PARI/GP `polsubcyclo`. *)
  val polsubcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `polsubcyclofast ctx args` invokes PARI/GP `polsubcyclofast` via `lib/math/poly` `SpecialPoly (polsubcyclofast)`.

     Equivalents: PARI/GP `polsubcyclofast`. *)
  val polsubcyclofast : PariGen.ctx -> args -> PariGen.gen

  (* `polsylvestermatrix ctx args` invokes PARI/GP `polsylvestermatrix` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polsylvestermatrix)`.

     Equivalents: PARI/GP `polsylvestermatrix`. *)
  val polsylvestermatrix : PariGen.ctx -> args -> PariGen.gen

  (* `polsym ctx args` invokes PARI/GP `polsym` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polsym)`.

     Equivalents: PARI/GP `polsym`. *)
  val polsym : PariGen.ctx -> args -> PariGen.gen

  (* `poltchebi ctx args` invokes PARI/GP `poltchebi` via `lib/math/poly` `SpecialPoly (poltchebi)`.

     Equivalents: PARI/GP `poltchebi`. *)
  val poltchebi : PariGen.ctx -> args -> PariGen.gen

  (* `polteichmuller ctx args` invokes PARI/GP `polteichmuller` via `lib/math/padic` `PadicPoly (polteichmuller)`.

     Equivalents: PARI/GP `polteichmuller`. *)
  val polteichmuller : PariGen.ctx -> args -> PariGen.gen

  (* `poltomonic ctx args` invokes PARI/GP `poltomonic` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poltomonic)`.

     Equivalents: PARI/GP `poltomonic`. *)
  val poltomonic : PariGen.ctx -> args -> PariGen.gen

  (* `polzagier ctx args` invokes PARI/GP `polzagier` via `lib/math/poly` `SpecialPoly (polzagier)`.

     Equivalents: PARI/GP `polzagier`. *)
  val polzagier : PariGen.ctx -> args -> PariGen.gen

  (* `seralgdep ctx args` invokes PARI/GP `seralgdep` via `lib/math/poly` `PowerSeries (seralgdep)`.

     Equivalents: PARI/GP `seralgdep`. *)
  val seralgdep : PariGen.ctx -> args -> PariGen.gen

  (* `serconvol ctx args` invokes PARI/GP `serconvol` via `lib/math/poly` `PowerSeries (serconvol)`.

     Equivalents: PARI/GP `serconvol`. *)
  val serconvol : PariGen.ctx -> args -> PariGen.gen

  (* `serdiffdep ctx args` invokes PARI/GP `serdiffdep` via `lib/math/poly` `PowerSeries (serdiffdep)`.

     Equivalents: PARI/GP `serdiffdep`. *)
  val serdiffdep : PariGen.ctx -> args -> PariGen.gen

  (* `serlaplace ctx args` invokes PARI/GP `serlaplace` via `lib/math/poly` `PowerSeries (serlaplace)`.

     Equivalents: PARI/GP `serlaplace`. *)
  val serlaplace : PariGen.ctx -> args -> PariGen.gen

  (* `serreverse ctx args` invokes PARI/GP `serreverse` via `lib/math/poly` `PowerSeries (serreverse)`.

     Equivalents: PARI/GP `serreverse`. *)
  val serreverse : PariGen.ctx -> args -> PariGen.gen

  (* `subst ctx args` invokes PARI/GP `subst` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (subst)`.

     Equivalents: PARI/GP `subst`. *)
  val subst : PariGen.ctx -> args -> PariGen.gen

  (* `substpol ctx args` invokes PARI/GP `substpol` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (substpol)`.

     Equivalents: PARI/GP `substpol`. *)
  val substpol : PariGen.ctx -> args -> PariGen.gen

  (* `substvec ctx args` invokes PARI/GP `substvec` via `lib/math/poly` `MPoly (substvec)`.

     Equivalents: PARI/GP `substvec`. *)
  val substvec : PariGen.ctx -> args -> PariGen.gen

  (* `sumformal ctx args` invokes PARI/GP `sumformal` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (sumformal)`.

     Equivalents: PARI/GP `sumformal`. *)
  val sumformal : PariGen.ctx -> args -> PariGen.gen

  (* `taylor ctx args` invokes PARI/GP `taylor` via `lib/math/poly` `PowerSeries (taylor)`.

     Equivalents: PARI/GP `taylor`. *)
  val taylor : PariGen.ctx -> args -> PariGen.gen

  (* ---- Programming (12 functions) ---- *)

  (* `forcomposite ctx args body` runs PARI/GP `_forcomposite_init` iterator via `lib/math/nt` `MathIter.composites`.

     Equivalents: PARI/GP `_forcomposite_init`. *)
  val forcomposite : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `fordiv ctx args body` runs PARI/GP `fordiv` iterator via `lib/math/nt` `MathIter.divisors`.

     Equivalents: PARI/GP `fordiv`. *)
  val fordiv : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `fordivfactored ctx args body` runs PARI/GP `fordivfactored` iterator via `lib/math/nt` `MathIter.divisorsFactored`.

     Equivalents: PARI/GP `fordivfactored`. *)
  val fordivfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forfactored ctx args body` runs PARI/GP `forfactored` iterator via `lib/math/nt` `MathIter.factored`.

     Equivalents: PARI/GP `forfactored`. *)
  val forfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forpart ctx args body` runs PARI/GP `_forpart_init` iterator via `lib/math/nt` `MathIter.parts`.

     Equivalents: PARI/GP `_forpart_init`. *)
  val forpart : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forperm ctx args body` runs PARI/GP `_forperm_init` iterator via `lib/math/nt` `MathIter.perms`.

     Equivalents: PARI/GP `_forperm_init`. *)
  val forperm : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forprime ctx args body` runs PARI/GP `_diffptr` iterator via `lib/math/nt` `MathIter.primes`.

     Equivalents: PARI/GP `_diffptr`. *)
  val forprime : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forprimestep ctx args body` runs PARI/GP `_forprimestep_init` iterator via `lib/math/nt` `MathIter.primeStep`.

     Equivalents: PARI/GP `_forprimestep_init`. *)
  val forprimestep : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forsquarefree ctx args body` runs PARI/GP `forsquarefree` iterator via `lib/math/nt` `MathIter.squareFree`.

     Equivalents: PARI/GP `forsquarefree`. *)
  val forsquarefree : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forsubgroup ctx args body` runs PARI/GP `forsubgroup` iterator via `lib/math/nt` `MathIter.subgroups`.

     Equivalents: PARI/GP `forsubgroup`. *)
  val forsubgroup : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forsubset ctx args body` runs PARI/GP `_forsubset_init` iterator via `lib/math/nt` `MathIter.subsets`.

     Equivalents: PARI/GP `_forsubset_init`. *)
  val forsubset : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forvec ctx args body` runs PARI/GP `_forvec_init` iterator via `lib/math/nt` `MathIter.vecs`.

     Equivalents: PARI/GP `_forvec_init`. *)
  val forvec : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* ---- Quadratic (13 functions) ---- *)

  (* `qfbclassno ctx args` invokes PARI/GP `qfbclassno` via `lib/math/nt` `Qfb (qfbclassno)`.

     Equivalents: PARI/GP `qfbclassno`. *)
  val qfbclassno : PariGen.ctx -> args -> PariGen.gen

  (* `qfbcomp ctx args` invokes PARI/GP `qfbcomp` via `lib/math/nt` `Qfb (qfbcomp)`.

     Equivalents: PARI/GP `qfbcomp`. *)
  val qfbcomp : PariGen.ctx -> args -> PariGen.gen

  (* `qfbcompraw ctx args` invokes PARI/GP `qfbcompraw` via `lib/math/nt` `Qfb (qfbcompraw)`.

     Equivalents: PARI/GP `qfbcompraw`. *)
  val qfbcompraw : PariGen.ctx -> args -> PariGen.gen

  (* `qfbcornacchia ctx args` invokes PARI/GP `qfbcornacchia` via `lib/math/nt` `Qfb (qfbcornacchia)`.

     Equivalents: PARI/GP `qfbcornacchia`. *)
  val qfbcornacchia : PariGen.ctx -> args -> PariGen.gen

  (* `qfbhclassno ctx args` invokes PARI/GP `qfbhclassno` via `lib/math/nt` `Qfb (qfbhclassno)`.

     Equivalents: PARI/GP `qfbhclassno`. *)
  val qfbhclassno : PariGen.ctx -> args -> PariGen.gen

  (* `qfbnucomp ctx args` invokes PARI/GP `qfbnucomp` via `lib/math/nt` `Qfb (qfbnucomp)`.

     Equivalents: PARI/GP `qfbnucomp`. *)
  val qfbnucomp : PariGen.ctx -> args -> PariGen.gen

  (* `qfbnupow ctx args` invokes PARI/GP `qfbnupow` via `lib/math/nt` `Qfb (qfbnupow)`.

     Equivalents: PARI/GP `qfbnupow`. *)
  val qfbnupow : PariGen.ctx -> args -> PariGen.gen

  (* `qfbpow ctx args` invokes PARI/GP `qfbpow` via `lib/math/nt` `Qfb (qfbpow)`.

     Equivalents: PARI/GP `qfbpow`. *)
  val qfbpow : PariGen.ctx -> args -> PariGen.gen

  (* `qfbpowraw ctx args` invokes PARI/GP `qfbpowraw` via `lib/math/nt` `Qfb (qfbpowraw)`.

     Equivalents: PARI/GP `qfbpowraw`. *)
  val qfbpowraw : PariGen.ctx -> args -> PariGen.gen

  (* `qfbprimeform ctx args` invokes PARI/GP `qfbprimeform` via `lib/math/nt` `Qfb (qfbprimeform)`.

     Equivalents: PARI/GP `qfbprimeform`. *)
  val qfbprimeform : PariGen.ctx -> args -> PariGen.gen

  (* `qfbred ctx args` invokes PARI/GP `qfbred` via `lib/math/nt` `Qfb (qfbred)`.

     Equivalents: PARI/GP `qfbred`. *)
  val qfbred : PariGen.ctx -> args -> PariGen.gen

  (* `qfbredsl2 ctx args` invokes PARI/GP `qfbredsl2` via `lib/math/nt` `Qfb (qfbredsl2)`.

     Equivalents: PARI/GP `qfbredsl2`. *)
  val qfbredsl2 : PariGen.ctx -> args -> PariGen.gen

  (* `qfbsolve ctx args` invokes PARI/GP `qfbsolve` via `lib/math/nt` `Qfb (qfbsolve)`.

     Equivalents: PARI/GP `qfbsolve`. *)
  val qfbsolve : PariGen.ctx -> args -> PariGen.gen

  (* ---- Sums (39 functions) ---- *)

  (* `asympnum ctx args` invokes PARI/GP `asympnum` via `lib/math/realinf` `BallAnalysis (asympnum)`.

     Equivalents: PARI/GP `asympnum`. *)
  val asympnum : PariGen.ctx -> args -> PariGen.gen

  (* `asympnumraw ctx args` invokes PARI/GP `asympnumraw` via `lib/math/realinf` `BallAnalysis (asympnumraw)`.

     Equivalents: PARI/GP `asympnumraw`. *)
  val asympnumraw : PariGen.ctx -> args -> PariGen.gen

  (* `contfraceval ctx args` invokes PARI/GP `contfraceval` via `lib/math/realinf` `BallAnalysis (contfraceval)`.

     Equivalents: PARI/GP `contfraceval`. *)
  val contfraceval : PariGen.ctx -> args -> PariGen.gen

  (* `contfracinit ctx args` invokes PARI/GP `contfracinit` via `lib/math/realinf` `BallAnalysis (contfracinit)`.

     Equivalents: PARI/GP `contfracinit`. *)
  val contfracinit : PariGen.ctx -> args -> PariGen.gen

  (* `derivnum ctx args` invokes PARI/GP `derivnum` via `lib/math/realinf` `BallAnalysis (derivnum)`.

     Equivalents: PARI/GP `derivnum`. *)
  val derivnum : PariGen.ctx -> args -> PariGen.gen

  (* `intcirc ctx args` invokes PARI/GP `intcirc` via `lib/math/realinf` `BallAnalysis (intcirc)`.

     Equivalents: PARI/GP `intcirc`. *)
  val intcirc : PariGen.ctx -> args -> PariGen.gen

  (* `intfuncinit ctx args` invokes PARI/GP `intfuncinit` via `lib/math/realinf` `BallAnalysis (intfuncinit)`.

     Equivalents: PARI/GP `intfuncinit`. *)
  val intfuncinit : PariGen.ctx -> args -> PariGen.gen

  (* `intnum ctx args` invokes PARI/GP `intnum` via `lib/math/realinf` `BallAnalysis (intnum)`.

     Equivalents: PARI/GP `intnum`. *)
  val intnum : PariGen.ctx -> args -> PariGen.gen

  (* `intnumgauss ctx args` invokes PARI/GP `intnumgauss` via `lib/math/realinf` `BallAnalysis (intnumgauss)`.

     Equivalents: PARI/GP `intnumgauss`. *)
  val intnumgauss : PariGen.ctx -> args -> PariGen.gen

  (* `intnumgaussinit ctx args` invokes PARI/GP `intnumgaussinit` via `lib/math/realinf` `BallAnalysis (intnumgaussinit)`.

     Equivalents: PARI/GP `intnumgaussinit`. *)
  val intnumgaussinit : PariGen.ctx -> args -> PariGen.gen

  (* `intnuminit ctx args` invokes PARI/GP `intnuminit` via `lib/math/realinf` `BallAnalysis (intnuminit)`.

     Equivalents: PARI/GP `intnuminit`. *)
  val intnuminit : PariGen.ctx -> args -> PariGen.gen

  (* `intnumosc ctx args` invokes PARI/GP `intnumosc` via `lib/math/realinf` `BallAnalysis (intnumosc)`.

     Equivalents: PARI/GP `intnumosc`. *)
  val intnumosc : PariGen.ctx -> args -> PariGen.gen

  (* `intnumromb ctx args` invokes PARI/GP `intnumromb` via `lib/math/realinf` `BallAnalysis (intnumromb)`.

     Equivalents: PARI/GP `intnumromb`. *)
  val intnumromb : PariGen.ctx -> args -> PariGen.gen

  (* `laurentseries ctx args` invokes PARI/GP `laurentseries` via `lib/math/realinf` `BallAnalysis (laurentseries)`.

     Equivalents: PARI/GP `laurentseries`. *)
  val laurentseries : PariGen.ctx -> args -> PariGen.gen

  (* `limitnum ctx args` invokes PARI/GP `limitnum` via `lib/math/realinf` `BallAnalysis (limitnum)`.

     Equivalents: PARI/GP `limitnum`. *)
  val limitnum : PariGen.ctx -> args -> PariGen.gen

  (* `prod ctx args` invokes PARI/GP `prod` via `lib/math/algebra` `RingCtx (prod)`.

     Equivalents: PARI/GP `prod`. *)
  val prod : PariGen.ctx -> args -> PariGen.gen

  (* `prodeuler ctx args` invokes PARI/GP `prodeuler` via `lib/math/realinf` `BallAnalysis (prodeuler)`.

     Equivalents: PARI/GP `prodeuler`. *)
  val prodeuler : PariGen.ctx -> args -> PariGen.gen

  (* `prodeulerrat ctx args` invokes PARI/GP `prodeulerrat` via `lib/math/realinf` `BallAnalysis (prodeulerrat)`.

     Equivalents: PARI/GP `prodeulerrat`. *)
  val prodeulerrat : PariGen.ctx -> args -> PariGen.gen

  (* `prodinf ctx args` invokes PARI/GP `prodinf` via `lib/math/realinf` `BallAnalysis (prodinf)`.

     Equivalents: PARI/GP `prodinf`. *)
  val prodinf : PariGen.ctx -> args -> PariGen.gen

  (* `prodnumrat ctx args` invokes PARI/GP `prodnumrat` via `lib/math/realinf` `BallAnalysis (prodnumrat)`.

     Equivalents: PARI/GP `prodnumrat`. *)
  val prodnumrat : PariGen.ctx -> args -> PariGen.gen

  (* `solve ctx args` invokes PARI/GP `solve` via `lib/math/realinf` `BallAnalysis (solve)`.

     Equivalents: PARI/GP `solve`. *)
  val solve : PariGen.ctx -> args -> PariGen.gen

  (* `solvestep ctx args` invokes PARI/GP `solvestep` via `lib/math/realinf` `BallAnalysis (solvestep)`.

     Equivalents: PARI/GP `solvestep`. *)
  val solvestep : PariGen.ctx -> args -> PariGen.gen

  (* `sum ctx args` invokes PARI/GP `sum` via `lib/math/algebra` `RingCtx (sum)`.

     Equivalents: PARI/GP `sum`. *)
  val sum : PariGen.ctx -> args -> PariGen.gen

  (* `sumalt ctx args` invokes PARI/GP `sumalt` via `lib/math/realinf` `BallAnalysis (sumalt)`.

     Equivalents: PARI/GP `sumalt`. *)
  val sumalt : PariGen.ctx -> args -> PariGen.gen

  (* `sumdiv ctx args` invokes PARI/GP `sumdiv` via `lib/math/nt` `ArithFn (sumdiv)`.

     Equivalents: PARI/GP `sumdiv`. *)
  val sumdiv : PariGen.ctx -> args -> PariGen.gen

  (* `sumdivmult ctx args` invokes PARI/GP `sumdivmult` via `lib/math/nt` `ArithFn (sumdivmult)`.

     Equivalents: PARI/GP `sumdivmult`. *)
  val sumdivmult : PariGen.ctx -> args -> PariGen.gen

  (* `sumeulerrat ctx args` invokes PARI/GP `sumeulerrat` via `lib/math/realinf` `BallAnalysis (sumeulerrat)`.

     Equivalents: PARI/GP `sumeulerrat`. *)
  val sumeulerrat : PariGen.ctx -> args -> PariGen.gen

  (* `suminf ctx args` invokes PARI/GP `suminf` via `lib/math/realinf` `BallAnalysis (suminf)`.

     Equivalents: PARI/GP `suminf`. *)
  val suminf : PariGen.ctx -> args -> PariGen.gen

  (* `sumnum ctx args` invokes PARI/GP `sumnum` via `lib/math/realinf` `BallAnalysis (sumnum)`.

     Equivalents: PARI/GP `sumnum`. *)
  val sumnum : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumap ctx args` invokes PARI/GP `sumnumap` via `lib/math/realinf` `BallAnalysis (sumnumap)`.

     Equivalents: PARI/GP `sumnumap`. *)
  val sumnumap : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumapinit ctx args` invokes PARI/GP `sumnumapinit` via `lib/math/realinf` `BallAnalysis (sumnumapinit)`.

     Equivalents: PARI/GP `sumnumapinit`. *)
  val sumnumapinit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnuminit ctx args` invokes PARI/GP `sumnuminit` via `lib/math/realinf` `BallAnalysis (sumnuminit)`.

     Equivalents: PARI/GP `sumnuminit`. *)
  val sumnuminit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumlagrange ctx args` invokes PARI/GP `sumnumlagrange` via `lib/math/realinf` `BallAnalysis (sumnumlagrange)`.

     Equivalents: PARI/GP `sumnumlagrange`. *)
  val sumnumlagrange : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumlagrangeinit ctx args` invokes PARI/GP `sumnumlagrangeinit` via `lib/math/realinf` `BallAnalysis (sumnumlagrangeinit)`.

     Equivalents: PARI/GP `sumnumlagrangeinit`. *)
  val sumnumlagrangeinit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnummonien ctx args` invokes PARI/GP `sumnummonien` via `lib/math/realinf` `BallAnalysis (sumnummonien)`.

     Equivalents: PARI/GP `sumnummonien`. *)
  val sumnummonien : PariGen.ctx -> args -> PariGen.gen

  (* `sumnummonieninit ctx args` invokes PARI/GP `sumnummonieninit` via `lib/math/realinf` `BallAnalysis (sumnummonieninit)`.

     Equivalents: PARI/GP `sumnummonieninit`. *)
  val sumnummonieninit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumrat ctx args` invokes PARI/GP `sumnumrat` via `lib/math/realinf` `BallAnalysis (sumnumrat)`.

     Equivalents: PARI/GP `sumnumrat`. *)
  val sumnumrat : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumsidi ctx args` invokes PARI/GP `sumnumsidi` via `lib/math/realinf` `BallAnalysis (sumnumsidi)`.

     Equivalents: PARI/GP `sumnumsidi`. *)
  val sumnumsidi : PariGen.ctx -> args -> PariGen.gen

  (* `sumpos ctx args` invokes PARI/GP `sumpos` via `lib/math/realinf` `BallAnalysis (sumpos)`.

     Equivalents: PARI/GP `sumpos`. *)
  val sumpos : PariGen.ctx -> args -> PariGen.gen

  (* ---- Transcendental (75 functions) ---- *)

  (* `Catalan ctx args` invokes PARI/GP `Catalan` via `lib/math/realinf` `RealConst (Catalan)`.

     Equivalents: PARI/GP `Catalan`. *)
  val Catalan : PariGen.ctx -> args -> PariGen.gen

  (* `Euler ctx args` invokes PARI/GP `Euler` via `lib/math/realinf` `RealConst (Euler)`.

     Equivalents: PARI/GP `Euler`. *)
  val Euler : PariGen.ctx -> args -> PariGen.gen

  (* `I ctx args` invokes PARI/GP `I` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (I)`.

     Equivalents: PARI/GP `I`. *)
  val I : PariGen.ctx -> args -> PariGen.gen

  (* `Pi ctx args` invokes PARI/GP `Pi` via `lib/math/realinf` `RealConst (Pi)`.

     Equivalents: PARI/GP `Pi`. *)
  val Pi : PariGen.ctx -> args -> PariGen.gen

  (* `abs ctx args` invokes PARI/GP `abs` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (abs)`.

     Equivalents: PARI/GP `abs`. *)
  val abs : PariGen.ctx -> args -> PariGen.gen

  (* `acos ctx args` invokes PARI/GP `acos` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (acos)`.

     Equivalents: PARI/GP `acos`. *)
  val acos : PariGen.ctx -> args -> PariGen.gen

  (* `acosh ctx args` invokes PARI/GP `acosh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (acosh)`.

     Equivalents: PARI/GP `acosh`. *)
  val acosh : PariGen.ctx -> args -> PariGen.gen

  (* `agm ctx args` invokes PARI/GP `agm` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (agm)`.

     Equivalents: PARI/GP `agm`. *)
  val agm : PariGen.ctx -> args -> PariGen.gen

  (* `airy ctx args` invokes PARI/GP `airy` via `lib/math/realinf` `SpecialBall / SpecialBallExt (airy)`.

     Equivalents: PARI/GP `airy`. *)
  val airy : PariGen.ctx -> args -> PariGen.gen

  (* `arg ctx args` invokes PARI/GP `arg` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (arg)`.

     Equivalents: PARI/GP `arg`. *)
  val arg : PariGen.ctx -> args -> PariGen.gen

  (* `asin ctx args` invokes PARI/GP `asin` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (asin)`.

     Equivalents: PARI/GP `asin`. *)
  val asin : PariGen.ctx -> args -> PariGen.gen

  (* `asinh ctx args` invokes PARI/GP `asinh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (asinh)`.

     Equivalents: PARI/GP `asinh`. *)
  val asinh : PariGen.ctx -> args -> PariGen.gen

  (* `atan ctx args` invokes PARI/GP `atan` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (atan)`.

     Equivalents: PARI/GP `atan`. *)
  val atan : PariGen.ctx -> args -> PariGen.gen

  (* `atanh ctx args` invokes PARI/GP `atanh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (atanh)`.

     Equivalents: PARI/GP `atanh`. *)
  val atanh : PariGen.ctx -> args -> PariGen.gen

  (* `besselh1 ctx args` invokes PARI/GP `besselh1` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselh1)`.

     Equivalents: PARI/GP `besselh1`. *)
  val besselh1 : PariGen.ctx -> args -> PariGen.gen

  (* `besselh2 ctx args` invokes PARI/GP `besselh2` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselh2)`.

     Equivalents: PARI/GP `besselh2`. *)
  val besselh2 : PariGen.ctx -> args -> PariGen.gen

  (* `besseli ctx args` invokes PARI/GP `besseli` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseli)`.

     Equivalents: PARI/GP `besseli`. *)
  val besseli : PariGen.ctx -> args -> PariGen.gen

  (* `besselj ctx args` invokes PARI/GP `besselj` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselj)`.

     Equivalents: PARI/GP `besselj`. *)
  val besselj : PariGen.ctx -> args -> PariGen.gen

  (* `besseljh ctx args` invokes PARI/GP `besseljh` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseljh)`.

     Equivalents: PARI/GP `besseljh`. *)
  val besseljh : PariGen.ctx -> args -> PariGen.gen

  (* `besseljzero ctx args` invokes PARI/GP `besseljzero` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseljzero)`.

     Equivalents: PARI/GP `besseljzero`. *)
  val besseljzero : PariGen.ctx -> args -> PariGen.gen

  (* `besselk ctx args` invokes PARI/GP `besselk` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselk)`.

     Equivalents: PARI/GP `besselk`. *)
  val besselk : PariGen.ctx -> args -> PariGen.gen

  (* `besseln ctx args` invokes PARI/GP `besseln` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseln)`.

     Equivalents: PARI/GP `besseln`. *)
  val besseln : PariGen.ctx -> args -> PariGen.gen

  (* `bessely ctx args` invokes PARI/GP `bessely` via `lib/math/realinf` `SpecialBall / SpecialBallExt (bessely)`.

     Equivalents: PARI/GP `bessely`. *)
  val bessely : PariGen.ctx -> args -> PariGen.gen

  (* `besselyzero ctx args` invokes PARI/GP `besselyzero` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselyzero)`.

     Equivalents: PARI/GP `besselyzero`. *)
  val besselyzero : PariGen.ctx -> args -> PariGen.gen

  (* `cos ctx args` invokes PARI/GP `cos` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cos)`.

     Equivalents: PARI/GP `cos`. *)
  val cos : PariGen.ctx -> args -> PariGen.gen

  (* `cosh ctx args` invokes PARI/GP `cosh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cosh)`.

     Equivalents: PARI/GP `cosh`. *)
  val cosh : PariGen.ctx -> args -> PariGen.gen

  (* `cotan ctx args` invokes PARI/GP `cotan` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cotan)`.

     Equivalents: PARI/GP `cotan`. *)
  val cotan : PariGen.ctx -> args -> PariGen.gen

  (* `cotanh ctx args` invokes PARI/GP `cotanh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cotanh)`.

     Equivalents: PARI/GP `cotanh`. *)
  val cotanh : PariGen.ctx -> args -> PariGen.gen

  (* `dilog ctx args` invokes PARI/GP `dilog` via `lib/math/realinf` `SpecialBall / SpecialBallExt (dilog)`.

     Equivalents: PARI/GP `dilog`. *)
  val dilog : PariGen.ctx -> args -> PariGen.gen

  (* `eint1 ctx args` invokes PARI/GP `eint1` via `lib/math/realinf` `SpecialBall / SpecialBallExt (eint1)`.

     Equivalents: PARI/GP `eint1`. *)
  val eint1 : PariGen.ctx -> args -> PariGen.gen

  (* `ellE ctx args` invokes PARI/GP `ellE` via `lib/math/realinf` `SpecialBall / SpecialBallExt (ellE)`.

     Equivalents: PARI/GP `ellE`. *)
  val ellE : PariGen.ctx -> args -> PariGen.gen

  (* `ellK ctx args` invokes PARI/GP `ellK` via `lib/math/realinf` `SpecialBall / SpecialBallExt (ellK)`.

     Equivalents: PARI/GP `ellK`. *)
  val ellK : PariGen.ctx -> args -> PariGen.gen

  (* `elljacobi ctx args` invokes PARI/GP `elljacobi` via `lib/math/realinf` `SpecialBall / SpecialBallExt (elljacobi)`.

     Equivalents: PARI/GP `elljacobi`. *)
  val elljacobi : PariGen.ctx -> args -> PariGen.gen

  (* `erfc ctx args` invokes PARI/GP `erfc` via `lib/math/realinf` `SpecialBall / SpecialBallExt (erfc)`.

     Equivalents: PARI/GP `erfc`. *)
  val erfc : PariGen.ctx -> args -> PariGen.gen

  (* `eta ctx args` invokes PARI/GP `eta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (eta)`.

     Equivalents: PARI/GP `eta`. *)
  val eta : PariGen.ctx -> args -> PariGen.gen

  (* `exp ctx args` invokes PARI/GP `exp` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (exp)`.

     Equivalents: PARI/GP `exp`. *)
  val exp : PariGen.ctx -> args -> PariGen.gen

  (* `expm1 ctx args` invokes PARI/GP `expm1` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (expm1)`.

     Equivalents: PARI/GP `expm1`. *)
  val expm1 : PariGen.ctx -> args -> PariGen.gen

  (* `gamma ctx args` invokes PARI/GP `gamma` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gamma)`.

     Equivalents: PARI/GP `gamma`. *)
  val gamma : PariGen.ctx -> args -> PariGen.gen

  (* `gammah ctx args` invokes PARI/GP `gammah` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammah)`.

     Equivalents: PARI/GP `gammah`. *)
  val gammah : PariGen.ctx -> args -> PariGen.gen

  (* `gammamellininv ctx args` invokes PARI/GP `gammamellininv` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininv)`.

     Equivalents: PARI/GP `gammamellininv`. *)
  val gammamellininv : PariGen.ctx -> args -> PariGen.gen

  (* `gammamellininvasymp ctx args` invokes PARI/GP `gammamellininvasymp` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininvasymp)`.

     Equivalents: PARI/GP `gammamellininvasymp`. *)
  val gammamellininvasymp : PariGen.ctx -> args -> PariGen.gen

  (* `gammamellininvinit ctx args` invokes PARI/GP `gammamellininvinit` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininvinit)`.

     Equivalents: PARI/GP `gammamellininvinit`. *)
  val gammamellininvinit : PariGen.ctx -> args -> PariGen.gen

  (* `hypergeom ctx args` invokes PARI/GP `hypergeom` via `lib/math/realinf` `SpecialBall / SpecialBallExt (hypergeom)`.

     Equivalents: PARI/GP `hypergeom`. *)
  val hypergeom : PariGen.ctx -> args -> PariGen.gen

  (* `hyperu ctx args` invokes PARI/GP `hyperu` via `lib/math/realinf` `SpecialBall / SpecialBallExt (hyperu)`.

     Equivalents: PARI/GP `hyperu`. *)
  val hyperu : PariGen.ctx -> args -> PariGen.gen

  (* `incgam ctx args` invokes PARI/GP `incgam` via `lib/math/realinf` `SpecialBall / SpecialBallExt (incgam)`.

     Equivalents: PARI/GP `incgam`. *)
  val incgam : PariGen.ctx -> args -> PariGen.gen

  (* `incgamc ctx args` invokes PARI/GP `incgamc` via `lib/math/realinf` `SpecialBall / SpecialBallExt (incgamc)`.

     Equivalents: PARI/GP `incgamc`. *)
  val incgamc : PariGen.ctx -> args -> PariGen.gen

  (* `lambertw ctx args` invokes PARI/GP `lambertw` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lambertw)`.

     Equivalents: PARI/GP `lambertw`. *)
  val lambertw : PariGen.ctx -> args -> PariGen.gen

  (* `lerchphi ctx args` invokes PARI/GP `lerchphi` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lerchphi)`.

     Equivalents: PARI/GP `lerchphi`. *)
  val lerchphi : PariGen.ctx -> args -> PariGen.gen

  (* `lerchzeta ctx args` invokes PARI/GP `lerchzeta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lerchzeta)`.

     Equivalents: PARI/GP `lerchzeta`. *)
  val lerchzeta : PariGen.ctx -> args -> PariGen.gen

  (* `lngamma ctx args` invokes PARI/GP `lngamma` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lngamma)`.

     Equivalents: PARI/GP `lngamma`. *)
  val lngamma : PariGen.ctx -> args -> PariGen.gen

  (* `log ctx args` invokes PARI/GP `log` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (log)`.

     Equivalents: PARI/GP `log`. *)
  val log : PariGen.ctx -> args -> PariGen.gen

  (* `log1p ctx args` invokes PARI/GP `log1p` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (log1p)`.

     Equivalents: PARI/GP `log1p`. *)
  val log1p : PariGen.ctx -> args -> PariGen.gen

  (* `polylog ctx args` invokes PARI/GP `polylog` via `lib/math/realinf` `SpecialBall / SpecialBallExt (polylog)`.

     Equivalents: PARI/GP `polylog`. *)
  val polylog : PariGen.ctx -> args -> PariGen.gen

  (* `polylogmult ctx args` invokes PARI/GP `polylogmult` via `lib/math/realinf` `SpecialBall / SpecialBallExt (polylogmult)`.

     Equivalents: PARI/GP `polylogmult`. *)
  val polylogmult : PariGen.ctx -> args -> PariGen.gen

  (* `psi ctx args` invokes PARI/GP `psi` via `lib/math/realinf` `SpecialBall / SpecialBallExt (psi)`.

     Equivalents: PARI/GP `psi`. *)
  val psi : PariGen.ctx -> args -> PariGen.gen

  (* `rootsof1 ctx args` invokes PARI/GP `rootsof1` via `lib/math/realinf` `SpecialBall / SpecialBallExt (rootsof1)`.

     Equivalents: PARI/GP `rootsof1`. *)
  val rootsof1 : PariGen.ctx -> args -> PariGen.gen

  (* `sin ctx args` invokes PARI/GP `sin` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sin)`.

     Equivalents: PARI/GP `sin`. *)
  val sin : PariGen.ctx -> args -> PariGen.gen

  (* `sinc ctx args` invokes PARI/GP `sinc` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sinc)`.

     Equivalents: PARI/GP `sinc`. *)
  val sinc : PariGen.ctx -> args -> PariGen.gen

  (* `sinh ctx args` invokes PARI/GP `sinh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sinh)`.

     Equivalents: PARI/GP `sinh`. *)
  val sinh : PariGen.ctx -> args -> PariGen.gen

  (* `sqr ctx args` invokes PARI/GP `sqr` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqr)`.

     Equivalents: PARI/GP `sqr`. *)
  val sqr : PariGen.ctx -> args -> PariGen.gen

  (* `sqrt ctx args` invokes PARI/GP `sqrt` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqrt)`.

     Equivalents: PARI/GP `sqrt`. *)
  val sqrt : PariGen.ctx -> args -> PariGen.gen

  (* `sqrtn ctx args` invokes PARI/GP `sqrtn` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqrtn)`.

     Equivalents: PARI/GP `sqrtn`. *)
  val sqrtn : PariGen.ctx -> args -> PariGen.gen

  (* `tan ctx args` invokes PARI/GP `tan` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (tan)`.

     Equivalents: PARI/GP `tan`. *)
  val tan : PariGen.ctx -> args -> PariGen.gen

  (* `tanh ctx args` invokes PARI/GP `tanh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (tanh)`.

     Equivalents: PARI/GP `tanh`. *)
  val tanh : PariGen.ctx -> args -> PariGen.gen

  (* `teichmuller ctx args` invokes PARI/GP `teichmuller` via `lib/math/padic` `Padic.teichmuller`.

     Equivalents: PARI/GP `teichmuller`. *)
  val teichmuller : PariGen.ctx -> args -> PariGen.gen

  (* `theta ctx args` invokes PARI/GP `theta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (theta)`.

     Equivalents: PARI/GP `theta`. *)
  val theta : PariGen.ctx -> args -> PariGen.gen

  (* `thetanull ctx args` invokes PARI/GP `thetanull` via `lib/math/realinf` `SpecialBall / SpecialBallExt (thetanull)`.

     Equivalents: PARI/GP `thetanull`. *)
  val thetanull : PariGen.ctx -> args -> PariGen.gen

  (* `thetanullk ctx args` invokes PARI/GP `thetanullk` via `lib/math/realinf` `SpecialBall / SpecialBallExt (thetanullk)`.

     Equivalents: PARI/GP `thetanullk`. *)
  val thetanullk : PariGen.ctx -> args -> PariGen.gen

  (* `weber ctx args` invokes PARI/GP `weber` via `lib/math/realinf` `SpecialBall / SpecialBallExt (weber)`.

     Equivalents: PARI/GP `weber`. *)
  val weber : PariGen.ctx -> args -> PariGen.gen

  (* `zeta ctx args` invokes PARI/GP `zeta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zeta)`.

     Equivalents: PARI/GP `zeta`. *)
  val zeta : PariGen.ctx -> args -> PariGen.gen

  (* `zetahurwitz ctx args` invokes PARI/GP `zetahurwitz` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetahurwitz)`.

     Equivalents: PARI/GP `zetahurwitz`. *)
  val zetahurwitz : PariGen.ctx -> args -> PariGen.gen

  (* `zetamult ctx args` invokes PARI/GP `zetamult` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamult)`.

     Equivalents: PARI/GP `zetamult`. *)
  val zetamult : PariGen.ctx -> args -> PariGen.gen

  (* `zetamultall ctx args` invokes PARI/GP `zetamultall` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultall)`.

     Equivalents: PARI/GP `zetamultall`. *)
  val zetamultall : PariGen.ctx -> args -> PariGen.gen

  (* `zetamultconvert ctx args` invokes PARI/GP `zetamultconvert` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultconvert)`.

     Equivalents: PARI/GP `zetamultconvert`. *)
  val zetamultconvert : PariGen.ctx -> args -> PariGen.gen

  (* `zetamultdual ctx args` invokes PARI/GP `zetamultdual` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultdual)`.

     Equivalents: PARI/GP `zetamultdual`. *)
  val zetamultdual : PariGen.ctx -> args -> PariGen.gen

  (* ---- Znstar (27 functions) ---- *)

  (* `charconj ctx args` invokes PARI/GP `charconj` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charconj)`.

     Equivalents: PARI/GP `charconj`. *)
  val charconj : PariGen.ctx -> args -> PariGen.gen

  (* `chardiv ctx args` invokes PARI/GP `chardiv` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chardiv)`.

     Equivalents: PARI/GP `chardiv`. *)
  val chardiv : PariGen.ctx -> args -> PariGen.gen

  (* `chareval ctx args` invokes PARI/GP `chareval` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chareval)`.

     Equivalents: PARI/GP `chareval`. *)
  val chareval : PariGen.ctx -> args -> PariGen.gen

  (* `chargalois ctx args` invokes PARI/GP `chargalois` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chargalois)`.

     Equivalents: PARI/GP `chargalois`. *)
  val chargalois : PariGen.ctx -> args -> PariGen.gen

  (* `charker ctx args` invokes PARI/GP `charker` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charker)`.

     Equivalents: PARI/GP `charker`. *)
  val charker : PariGen.ctx -> args -> PariGen.gen

  (* `charmul ctx args` invokes PARI/GP `charmul` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charmul)`.

     Equivalents: PARI/GP `charmul`. *)
  val charmul : PariGen.ctx -> args -> PariGen.gen

  (* `charorder ctx args` invokes PARI/GP `charorder` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charorder)`.

     Equivalents: PARI/GP `charorder`. *)
  val charorder : PariGen.ctx -> args -> PariGen.gen

  (* `charpow ctx args` invokes PARI/GP `charpow` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charpow)`.

     Equivalents: PARI/GP `charpow`. *)
  val charpow : PariGen.ctx -> args -> PariGen.gen

  (* `kronecker ctx args` invokes PARI/GP `kronecker` via `lib/math/nt` `ArithFn.kronecker`.

     Equivalents: PARI/GP `kronecker`. *)
  val kronecker : PariGen.ctx -> args -> PariGen.gen

  (* `znchar ctx args` invokes PARI/GP `znchar` via `lib/math/nt` `ZnStar (znchar)`.

     Equivalents: PARI/GP `znchar`. *)
  val znchar : PariGen.ctx -> args -> PariGen.gen

  (* `zncharconductor ctx args` invokes PARI/GP `zncharconductor` via `lib/math/nt` `ZnStar (zncharconductor)`.

     Equivalents: PARI/GP `zncharconductor`. *)
  val zncharconductor : PariGen.ctx -> args -> PariGen.gen

  (* `znchardecompose ctx args` invokes PARI/GP `znchardecompose` via `lib/math/nt` `ZnStar (znchardecompose)`.

     Equivalents: PARI/GP `znchardecompose`. *)
  val znchardecompose : PariGen.ctx -> args -> PariGen.gen

  (* `znchargauss ctx args` invokes PARI/GP `znchargauss` via `lib/math/nt` `ZnStar (znchargauss)`.

     Equivalents: PARI/GP `znchargauss`. *)
  val znchargauss : PariGen.ctx -> args -> PariGen.gen

  (* `zncharinduce ctx args` invokes PARI/GP `zncharinduce` via `lib/math/nt` `ZnStar (zncharinduce)`.

     Equivalents: PARI/GP `zncharinduce`. *)
  val zncharinduce : PariGen.ctx -> args -> PariGen.gen

  (* `zncharisodd ctx args` invokes PARI/GP `zncharisodd` via `lib/math/nt` `ZnStar (zncharisodd)`.

     Equivalents: PARI/GP `zncharisodd`. *)
  val zncharisodd : PariGen.ctx -> args -> PariGen.gen

  (* `znchartokronecker ctx args` invokes PARI/GP `znchartokronecker` via `lib/math/nt` `ZnStar (znchartokronecker)`.

     Equivalents: PARI/GP `znchartokronecker`. *)
  val znchartokronecker : PariGen.ctx -> args -> PariGen.gen

  (* `znchartoprimitive ctx args` invokes PARI/GP `znchartoprimitive` via `lib/math/nt` `ZnStar (znchartoprimitive)`.

     Equivalents: PARI/GP `znchartoprimitive`. *)
  val znchartoprimitive : PariGen.ctx -> args -> PariGen.gen

  (* `znconreychar ctx args` invokes PARI/GP `znconreychar` via `lib/math/nt` `ZnStar (znconreychar)`.

     Equivalents: PARI/GP `znconreychar`. *)
  val znconreychar : PariGen.ctx -> args -> PariGen.gen

  (* `znconreyconductor ctx args` invokes PARI/GP `znconreyconductor` via `lib/math/nt` `ZnStar (znconreyconductor)`.

     Equivalents: PARI/GP `znconreyconductor`. *)
  val znconreyconductor : PariGen.ctx -> args -> PariGen.gen

  (* `znconreyexp ctx args` invokes PARI/GP `znconreyexp` via `lib/math/nt` `ZnStar (znconreyexp)`.

     Equivalents: PARI/GP `znconreyexp`. *)
  val znconreyexp : PariGen.ctx -> args -> PariGen.gen

  (* `znconreylog ctx args` invokes PARI/GP `znconreylog` via `lib/math/nt` `ZnStar (znconreylog)`.

     Equivalents: PARI/GP `znconreylog`. *)
  val znconreylog : PariGen.ctx -> args -> PariGen.gen

  (* `zncoppersmith ctx args` invokes PARI/GP `zncoppersmith` via `lib/math/nt` `ZnStar (zncoppersmith)`.

     Equivalents: PARI/GP `zncoppersmith`. *)
  val zncoppersmith : PariGen.ctx -> args -> PariGen.gen

  (* `znlog ctx args` invokes PARI/GP `znlog` via `lib/math/nt` `ZnStar (znlog)`.

     Equivalents: PARI/GP `znlog`. *)
  val znlog : PariGen.ctx -> args -> PariGen.gen

  (* `znorder ctx args` invokes PARI/GP `znorder` via `lib/math/nt` `ZnStar (znorder)`.

     Equivalents: PARI/GP `znorder`. *)
  val znorder : PariGen.ctx -> args -> PariGen.gen

  (* `znprimroot ctx args` invokes PARI/GP `znprimroot` via `lib/math/nt` `ZnStar (znprimroot)`.

     Equivalents: PARI/GP `znprimroot`. *)
  val znprimroot : PariGen.ctx -> args -> PariGen.gen

  (* `znstar ctx args` invokes PARI/GP `znstar` via `lib/math/nt` `ZnStar (znstar)`.

     Equivalents: PARI/GP `znstar`. *)
  val znstar : PariGen.ctx -> args -> PariGen.gen

  (* `znsubgroupgenerators ctx args` invokes PARI/GP `znsubgroupgenerators` via `lib/math/nt` `ZnStar (znsubgroupgenerators)`.

     Equivalents: PARI/GP `znsubgroupgenerators`. *)
  val znsubgroupgenerators : PariGen.ctx -> args -> PariGen.gen

end

(* Shallow Wave-B PARI/GP compatibility wrapper delegating strictly to
   Layer 1 `lib/math/*` libraries and `PariGen`. *)

structure PariPart1 :> PARI_PART1 =
struct
  type args = PariGen.gen list

  (* ---- Internal argument unpacking and conversion helpers ---- *)

  fun argErr (oper : string, msg : string) : 'a =
    MathError.raiseError (MathError.Domain, "PariPart1." ^ oper, msg)

  fun expect0 (oper : string) (xs : args) : unit =
    case xs of [] => () | _ => argErr (oper, "expected 0 arguments")

  fun expect1 (oper : string) (xs : args) : PariGen.gen =
    case xs of [a] => a | _ => argErr (oper, "expected 1 argument")

  fun expect2 (oper : string) (xs : args) : PariGen.gen * PariGen.gen =
    case xs of [a, b] => (a, b) | _ => argErr (oper, "expected 2 arguments")

  fun expect3 (oper : string) (xs : args) : PariGen.gen * PariGen.gen * PariGen.gen =
    case xs of [a, b, c] => (a, b, c) | _ => argErr (oper, "expected 3 arguments")

  fun asInt (oper : string) (g : PariGen.gen) : IntInf.int =
    case g of
        PariGen.GInt n => n
      | _ => argErr (oper, "expected t_INT")

  fun asSmallInt (oper : string) (g : PariGen.gen) : int =
    let
      val n = asInt oper g
    in
      IntInf.toInt n handle Overflow => argErr (oper, "integer out of small int range")
    end

  fun asBoolFlag (oper : string) (g : PariGen.gen) : bool =
    case g of
        PariGen.GInt n => n <> IntInf.fromInt 0
      | _ => argErr (oper, "expected integer flag")

  fun asRat (oper : string) (g : PariGen.gen) : Rational.t =
    case g of
        PariGen.GInt n => Rational.fromIntInf n
      | PariGen.GFrac r => r
      | _ => argErr (oper, "expected t_INT or t_FRAC")

  fun asStr (oper : string) (g : PariGen.gen) : string =
    case g of
        PariGen.GStr s => s
      | _ => argErr (oper, "expected t_STR")

  fun asClosure (oper : string) (g : PariGen.gen) : PariGen.ctx * PariGen.gen list -> PariGen.gen =
    case g of
        PariGen.GClosure f => f
      | _ => argErr (oper, "expected t_CLOSURE")

  fun asVecList (oper : string) (g : PariGen.gen) : PariGen.gen list =
    case g of
        PariGen.GVec v => Vector.foldr op :: [] v
      | PariGen.GCol v => Vector.foldr op :: [] v
      | PariGen.GList xs => xs
      | PariGen.GVecSmall v => Vector.foldr (fn (n, acc) => PariGen.GInt (IntInf.fromInt n) :: acc) [] v
      | _ => argErr (oper, "expected t_VEC, t_COL, t_LIST, or t_VECSMALL")

  fun asVec (oper : string) (g : PariGen.gen) : PariGen.gen vector =
    case g of
        PariGen.GVec v => v
      | PariGen.GCol v => v
      | PariGen.GList xs => Vector.fromList xs
      | PariGen.GVecSmall v => Vector.map (fn n => PariGen.GInt (IntInf.fromInt n)) v
      | _ => argErr (oper, "expected vector")

  fun ratToGen (r : Rational.t) : PariGen.gen =
    if Rational.isInt r then PariGen.GInt (Rational.num r)
    else PariGen.GFrac r

  fun cballToGen (z : ComplexBall.t) : PariGen.gen =
    if ComplexBall.isReal z then PariGen.GReal (ComplexBall.re z)
    else PariGen.GComplex z

  fun boolToGen (b : bool) : PariGen.gen =
    PariGen.GInt (IntInf.fromInt (if b then 1 else 0))

  fun isZeroGen (g : PariGen.gen) : bool =
    case g of
        PariGen.GInt n => n = IntInf.fromInt 0
      | PariGen.GFrac r => Rational.isZero r
      | PariGen.GReal x => RealBall.isZero x
      | PariGen.GComplex z => ComplexBall.isZero z
      | PariGen.GIntMod (_, e) => Zn.isZero e
      | PariGen.GFfElt (_, e) => FiniteField.isZero e
      | PariGen.GPadic (_, x) => Padic.isZero x
      | PariGen.GQuad (_, a, b) => isZeroGen a andalso isZeroGen b
      | PariGen.GPolMod (_, p, _) => isZeroGen p
      | PariGen.GPol (_, cs) => Vector.foldl (fn (a, acc) => acc andalso isZeroGen a) true cs
      | PariGen.GRFrac (_, n, _) => isZeroGen n
      | _ => false

  fun normalizeSerCoeffs (valn : int, cs : PariGen.gen vector) : int * PariGen.gen vector =
    let
      val n = Vector.length cs
      fun firstNz i =
        if i >= n then n
        else if isZeroGen (Vector.sub (cs, i)) then firstNz (i + 1)
        else i
      val k = firstNz 0
    in
      if k = 0 then (valn, cs)
      else (valn + k, Vector.tabulate (n - k, fn i => Vector.sub (cs, i + k)))
    end

  fun sameFiniteField (f1 : FiniteField.field, f2 : FiniteField.field) : bool =
    FiniteField.prime f1 = FiniteField.prime f2
    andalso FiniteField.modulusPoly f1 = FiniteField.modulusPoly f2

  fun varPriority (c : PariGen.ctx, v : string) : int =
    let
      fun find [] _ = 1000000
        | find (h :: t) idx = if h = v then idx else find t (idx + 1)
    in
      find (#varOrder c) 0
    end

  fun varHigherThan (c : PariGen.ctx, v1 : string, v2 : string) : bool =
    let
      val p1 = varPriority (c, v1)
      val p2 = varPriority (c, v2)
    in
      if p1 <> p2 then p1 < p2
      else String.compare (v1, v2) = LESS
    end

  fun matDims (oper : string, m : PariGen.gen vector vector) : int * int =
    let
      val nr = Vector.length m
    in
      if nr = 0 then (0, 0)
      else
        let
          val nc = Vector.length (Vector.sub (m, 0))
          fun check i =
            if i >= nr then (nr, nc)
            else if Vector.length (Vector.sub (m, i)) <> nc then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1." ^ oper, "ragged matrix row lengths")
            else check (i + 1)
        in
          check 1
        end
    end

  fun ratToZn (oper : string, r : Zn.ring, q : Rational.t) : Zn.elem =
    let
      val numE = Zn.ofInt (r, Rational.num q)
      val denE = Zn.ofInt (r, Rational.den q)
    in
      case Zn.divOpt (r, numE, denE) of
          SOME res => res
        | NONE => MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "denominator not invertible mod m")
    end

  fun padicFromIntAtAbs (f : Padic.field, n : IntInf.int, absP : int) : Padic.t =
    if n = IntInf.fromInt 0 then Padic.zero (f, absP)
    else
      case MathBits.valuation (n, Padic.prime f) of
          NONE => Padic.zero (f, absP)
        | SOME (v, _) =>
            let val rel = absP - v
            in if rel < 1 then Padic.zero (f, absP) else Padic.fromInt (f, n, rel) end

  fun padicFromRatAtAbs (f : Padic.field, q : Rational.t, absP : int) : Padic.t =
    if Rational.isZero q then Padic.zero (f, absP)
    else
      let
        val p = Padic.prime f
        val vn = case MathBits.valuation (Rational.num q, p) of SOME (v, _) => v | NONE => absP
        val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
        val rel = absP - (vn - vd)
      in
        if rel < 1 then Padic.zero (f, absP)
        else Padic.fromRat (f, q, rel)
      end

  fun padicMulInt (f : Padic.field, x : Padic.t, n : IntInf.int) : PariGen.gen =
    if n = IntInf.fromInt 0 then PariGen.GInt (IntInf.fromInt 0)
    else if Padic.isZero x then
      let val vn = case MathBits.valuation (n, Padic.prime f) of SOME (v, _) => v | NONE => 0
      in PariGen.GPadic (f, Padic.zero (f, Padic.valuation x + vn)) end
    else
      PariGen.GPadic (f, Padic.mul (f, x, Padic.fromInt (f, n, Int.max (1, Padic.relPrec x))))

  fun padicMulRat (f : Padic.field, x : Padic.t, q : Rational.t) : PariGen.gen =
    if Rational.isZero q then PariGen.GInt (IntInf.fromInt 0)
    else if Padic.isZero x then
      let
        val p = Padic.prime f
        val vn = case MathBits.valuation (Rational.num q, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
      in
        PariGen.GPadic (f, Padic.zero (f, Padic.valuation x + vn - vd))
      end
    else
      PariGen.GPadic (f, Padic.mul (f, x, Padic.fromRat (f, q, Int.max (1, Padic.relPrec x))))

  fun padicDivInt (oper : string, f : Padic.field, x : Padic.t, n : IntInf.int) : PariGen.gen =
    if n = IntInf.fromInt 0 then
      MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "division by zero")
    else if Padic.isZero x then
      let val vn = case MathBits.valuation (n, Padic.prime f) of SOME (v, _) => v | NONE => 0
      in PariGen.GPadic (f, Padic.zero (f, Padic.valuation x - vn)) end
    else
      PariGen.GPadic (f, Padic.divF (f, x, Padic.fromInt (f, n, Int.max (1, Padic.relPrec x))))

  fun padicDivRat (oper : string, f : Padic.field, x : Padic.t, q : Rational.t) : PariGen.gen =
    if Rational.isZero q then
      MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "division by zero")
    else if Padic.isZero x then
      let
        val p = Padic.prime f
        val vn = case MathBits.valuation (Rational.num q, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
      in
        PariGen.GPadic (f, Padic.zero (f, Padic.valuation x - (vn - vd)))
      end
    else
      PariGen.GPadic (f, Padic.divF (f, x, Padic.fromRat (f, q, Int.max (1, Padic.relPrec x))))

  fun isNumericReal (g : PariGen.gen) : bool =
    case g of
        PariGen.GInt _ => true
      | PariGen.GFrac _ => true
      | PariGen.GReal _ => true
      | PariGen.GComplex z => ComplexBall.isReal z
      | _ => false

  fun isComplexOnly (g : PariGen.gen) : bool =
    case g of
        PariGen.GComplex z => not (ComplexBall.isReal z)
      | _ => false

  fun trimPolyCoeffs (cs : PariGen.gen vector) : PariGen.gen vector =
    let
      fun findLast i =
        if i < 0 then 0
        else if isZeroGen (Vector.sub (cs, i)) then findLast (i - 1)
        else i + 1
      val len = findLast (Vector.length cs - 1)
    in
      Vector.tabulate (len, fn i => Vector.sub (cs, i))
    end

  fun trimPol (v : string, cs : PariGen.gen vector) : PariGen.gen =
    PariGen.GPol (v, trimPolyCoeffs cs)

  fun intPolyToGen (v : string, p : IntPoly.t) : PariGen.gen =
    PariGen.GPol (v, Vector.map PariGen.GInt (IntPoly.toCoeffs p))

  fun ratPolyToGen (v : string, p : RatPoly.t) : PariGen.gen =
    PariGen.GPol (v, Vector.map ratToGen (RatPoly.toCoeffs p))

  fun genToIntPoly (oper : string) (g : PariGen.gen) : string * IntPoly.t =
    case g of
        PariGen.GPol (v, cs) => (v, IntPoly.fromCoeffs (Vector.map (asInt oper) cs))
      | PariGen.GInt n => ("x", IntPoly.const n)
      | _ => argErr (oper, "expected integer polynomial")

  fun genToRatPoly (oper : string) (g : PariGen.gen) : string * RatPoly.t =
    case g of
        PariGen.GPol (v, cs) => (v, RatPoly.fromCoeffs (Vector.map (asRat oper) cs))
      | PariGen.GInt n => ("x", RatPoly.const (Rational.fromIntInf n))
      | PariGen.GFrac r => ("x", RatPoly.const r)
      | _ => argErr (oper, "expected rational polynomial")

  fun isIntPolyGen (g : PariGen.gen) : bool =
    case g of
        PariGen.GPol (_, cs) =>
          Vector.foldl (fn (PariGen.GInt _, acc) => acc | (_, _) => false) true cs
      | _ => false

  fun isRatPolyGen (g : PariGen.gen) : bool =
    case g of
        PariGen.GPol (_, cs) =>
          Vector.foldl (fn (PariGen.GInt _, acc) => acc
                         | (PariGen.GFrac _, acc) => acc
                         | (_, _) => false) true cs
      | _ => false

  fun intMatToGen (m : IntMat.t) : PariGen.gen =
    PariGen.GMat (Vector.map (Vector.map PariGen.GInt) (IntMat.toRows m))

  fun ratMatToGen (m : RatMat.t) : PariGen.gen =
    PariGen.GMat (Vector.map (Vector.map ratToGen) (RatMat.toRows m))

  fun genToIntMat (oper : string) (g : PariGen.gen) : IntMat.t =
    case g of
        PariGen.GMat m => IntMat.fromRows (Vector.map (Vector.map (asInt oper)) m)
      | _ => argErr (oper, "expected integer matrix")

  fun genToRatMat (oper : string) (g : PariGen.gen) : RatMat.t =
    case g of
        PariGen.GMat m => RatMat.fromRows (Vector.map (Vector.map (asRat oper)) m)
      | _ => argErr (oper, "expected rational matrix")

  fun isIntMatGen (g : PariGen.gen) : bool =
    case g of
        PariGen.GMat m =>
          Vector.foldl (fn (row, acc) =>
            acc andalso Vector.foldl (fn (PariGen.GInt _, ok) => ok | (_, _) => false) true row) true m
      | _ => false

  fun isRatMatGen (g : PariGen.gen) : bool =
    case g of
        PariGen.GMat m =>
          Vector.foldl (fn (row, acc) =>
            acc andalso Vector.foldl (fn (PariGen.GInt _, ok) => ok
                                      | (PariGen.GFrac _, ok) => ok
                                      | (_, _) => false) true row) true m
      | _ => false

  fun genToRealMat (c : PariGen.ctx) (oper : string) (g : PariGen.gen) : BallLinAlg.real_mat =
    case g of
        PariGen.GMat m =>
          BallLinAlg.realFromRows (Vector.map (Vector.map (fn x => PariGen.toRealBall (c, x))) m)
      | _ => argErr (oper, "expected real matrix")

  fun realMatToGen (m : BallLinAlg.real_mat) : PariGen.gen =
    PariGen.GMat (Vector.fromList (List.map (fn row => Vector.fromList (List.map PariGen.GReal row))
                                            (BallLinAlg.realToLists m)))

  fun genToComplexMat (c : PariGen.ctx) (oper : string) (g : PariGen.gen) : BallLinAlg.complex_mat =
    case g of
        PariGen.GMat m =>
          BallLinAlg.complexFromRows (Vector.map (Vector.map (fn x => PariGen.toComplexBall (c, x))) m)
      | _ => argErr (oper, "expected complex matrix")

  fun complexMatToGen (m : BallLinAlg.complex_mat) : PariGen.gen =
    PariGen.GMat (Vector.fromList (List.map (fn row => Vector.fromList (List.map cballToGen row))
                                            (BallLinAlg.complexToLists m)))

  fun asRealEndpoint (c : PariGen.ctx) (oper : string) (g : PariGen.gen) : BallAnalysis.endpoint =
    case g of
        PariGen.GInf s => if s >= 0 then BallAnalysis.PosInf else BallAnalysis.NegInf
      | PariGen.GVec v =>
          if Vector.length v = 2 then
            case (Vector.sub (v, 0), Vector.sub (v, 1)) of
                (PariGen.GInf s, rateG) =>
                  BallAnalysis.ExpDecay {sign = if s >= 0 then 1 else ~1, rate = PariGen.toRealBall (c, rateG)}
              | (ptG, alphaG) =>
                  BallAnalysis.SingFinite {point = PariGen.toRealBall (c, ptG), alpha = PariGen.toRealBall (c, alphaG)}
          else argErr (oper, "expected 2-element endpoint singularity descriptor")
      | _ => BallAnalysis.Finite (PariGen.toRealBall (c, g))

  (* ---- Generic GP comparison and arithmetic over dynamic gen ---- *)

  fun typeRank (g : PariGen.gen) : int =
    case g of
        PariGen.GInt _ => 1
      | PariGen.GReal _ => 2
      | PariGen.GIntMod _ => 3
      | PariGen.GFrac _ => 4
      | PariGen.GFfElt _ => 5
      | PariGen.GComplex _ => 6
      | PariGen.GPadic _ => 7
      | PariGen.GQuad _ => 8
      | PariGen.GPolMod _ => 9
      | PariGen.GPol _ => 10
      | PariGen.GSer _ => 11
      | PariGen.GRFrac _ => 13
      | PariGen.GQfb _ => 14
      | PariGen.GVec _ => 17
      | PariGen.GCol _ => 18
      | PariGen.GMat _ => 19
      | PariGen.GList _ => 20
      | PariGen.GStr _ => 21
      | PariGen.GVecSmall _ => 22
      | PariGen.GInf _ => 24
      | PariGen.GMap _ => 25
      | _ => 30

  fun gCmp (c : PariGen.ctx) (a : PariGen.gen, b : PariGen.gen) : order =
    case (a, b) of
        (PariGen.GInf s1, PariGen.GInf s2) =>
          Int.compare (if s1 >= 0 then 1 else ~1, if s2 >= 0 then 1 else ~1)
      | (PariGen.GInf s1, _) => if s1 >= 0 then GREATER else LESS
      | (_, PariGen.GInf s2) => if s2 >= 0 then LESS else GREATER
      | (PariGen.GInt x, PariGen.GInt y) => IntInf.compare (x, y)
      | (PariGen.GFrac x, PariGen.GFrac y) => Rational.compare (x, y)
      | (PariGen.GInt x, PariGen.GFrac y) => Rational.compare (Rational.fromIntInf x, y)
      | (PariGen.GFrac x, PariGen.GInt y) => Rational.compare (x, Rational.fromIntInf y)
      | (PariGen.GReal _, _) =>
          if isNumericReal b then
            (case RealBall.compare (PariGen.toRealBall (c, a), PariGen.toRealBall (c, b)) of
                 SOME ord => ord
               | NONE => BigFloat.compare (RealBall.mid (PariGen.toRealBall (c, a)),
                                           RealBall.mid (PariGen.toRealBall (c, b))))
          else Int.compare (typeRank a, typeRank b)
      | (_, PariGen.GReal _) =>
          if isNumericReal a then
            (case RealBall.compare (PariGen.toRealBall (c, a), PariGen.toRealBall (c, b)) of
                 SOME ord => ord
               | NONE => BigFloat.compare (RealBall.mid (PariGen.toRealBall (c, a)),
                                           RealBall.mid (PariGen.toRealBall (c, b))))
          else Int.compare (typeRank a, typeRank b)
      | (PariGen.GStr s1, PariGen.GStr s2) => String.compare (s1, s2)
      | (PariGen.GVec v1, PariGen.GVec v2) => gCmpVec (c, v1, v2)
      | (PariGen.GCol v1, PariGen.GCol v2) => gCmpVec (c, v1, v2)
      | (PariGen.GVecSmall v1, PariGen.GVecSmall v2) =>
          let
            val l1 = Vector.length v1
            val l2 = Vector.length v2
            fun loop i =
              if i >= l1 then EQUAL
              else case Int.compare (Vector.sub (v1, i), Vector.sub (v2, i)) of
                       EQUAL => loop (i + 1)
                     | ord => ord
          in
            case Int.compare (l1, l2) of
                EQUAL => loop 0
              | ord => ord
          end
      | _ =>
          let
            val r1 = typeRank a
            val r2 = typeRank b
          in
            if r1 <> r2 then Int.compare (r1, r2)
            else String.compare (PariGen.formatGen (c, a), PariGen.formatGen (c, b))
          end

  and gCmpVec (c : PariGen.ctx, v1 : PariGen.gen vector, v2 : PariGen.gen vector) : order =
    let
      val l1 = Vector.length v1
      val l2 = Vector.length v2
      fun loop i =
        if i >= l1 then EQUAL
        else case gCmp c (Vector.sub (v1, i), Vector.sub (v2, i)) of
                 EQUAL => loop (i + 1)
               | ord => ord
    in
      case Int.compare (l1, l2) of
          EQUAL => loop 0
        | ord => ord
    end

  fun gLex (c : PariGen.ctx) (a : PariGen.gen, b : PariGen.gen) : order =
    let
      fun toSeqOpt (PariGen.GVec v) = SOME v
        | toSeqOpt (PariGen.GCol v) = SOME v
        | toSeqOpt (PariGen.GVecSmall v) = SOME (Vector.map (fn n => PariGen.GInt (IntInf.fromInt n)) v)
        | toSeqOpt _ = NONE
      fun lexVec (v1, v2) =
        let
          val l1 = Vector.length v1
          val l2 = Vector.length v2
          fun loop i =
            if i >= l1 andalso i >= l2 then EQUAL
            else if i >= l1 then LESS
            else if i >= l2 then GREATER
            else case gLex c (Vector.sub (v1, i), Vector.sub (v2, i)) of
                     EQUAL => loop (i + 1)
                   | ord => ord
        in
          loop 0
        end
    in
      case (toSeqOpt a, toSeqOpt b) of
          (SOME v1, SOME v2) => lexVec (v1, v2)
        | _ => gCmp c (a, b)
    end

  fun gNeg (c : PariGen.ctx) (g : PariGen.gen) : PariGen.gen =
    case g of
        PariGen.GInt n => PariGen.GInt (IntInf.~ n)
      | PariGen.GFrac r => ratToGen (Rational.~ r)
      | PariGen.GReal x => PariGen.GReal (RealBall.neg x)
      | PariGen.GComplex z => cballToGen (ComplexBall.neg z)
      | PariGen.GIntMod (r, e) => PariGen.GIntMod (r, Zn.neg (r, e))
      | PariGen.GFfElt (f, e) => PariGen.GFfElt (f, FiniteField.neg (f, e))
      | PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.neg (f, x))
      | PariGen.GQuad (p, a, b) => PariGen.GQuad (p, gNeg c a, gNeg c b)
      | PariGen.GPolMod (v, p, m) => PariGen.GPolMod (v, gNeg c p, m)
      | PariGen.GPol (v, cs) => PariGen.GPol (v, Vector.map (gNeg c) cs)
      | PariGen.GSer (v, valn, cs) => PariGen.GSer (v, valn, Vector.map (gNeg c) cs)
      | PariGen.GRFrac (v, n, d) => PariGen.GRFrac (v, gNeg c n, d)
      | PariGen.GVec v => PariGen.GVec (Vector.map (gNeg c) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (gNeg c) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (gNeg c)) m)
      | PariGen.GInf s => PariGen.GInf (if s >= 0 then ~1 else 1)
      | _ => argErr ("gNeg", "cannot negate " ^ PariGen.typeName g)

  and gAdd (c : PariGen.ctx) (a : PariGen.gen, b : PariGen.gen) : PariGen.gen =
    case (a, b) of
        (PariGen.GInf s1, PariGen.GInf s2) =>
          if (s1 >= 0) = (s2 >= 0) then PariGen.GInf (if s1 >= 0 then 1 else ~1)
          else argErr ("gAdd", "undefined oo - oo")
      | (PariGen.GInf s, _) =>
          if isNumericReal b then PariGen.GInf (if s >= 0 then 1 else ~1)
          else argErr ("gAdd", "cannot add oo and " ^ PariGen.typeName b)
      | (_, PariGen.GInf s) =>
          if isNumericReal a then PariGen.GInf (if s >= 0 then 1 else ~1)
          else argErr ("gAdd", "cannot add " ^ PariGen.typeName a ^ " and oo")
      | (PariGen.GInt x, PariGen.GInt y) => PariGen.GInt (IntInf.+ (x, y))
      | (PariGen.GFrac x, PariGen.GFrac y) => ratToGen (Rational.+ (x, y))
      | (PariGen.GInt x, PariGen.GFrac y) => ratToGen (Rational.+ (Rational.fromIntInf x, y))
      | (PariGen.GFrac x, PariGen.GInt y) => ratToGen (Rational.+ (x, Rational.fromIntInf y))
      | (PariGen.GIntMod (r1, e1), PariGen.GIntMod (r2, e2)) =>
          if Zn.modulus r1 = Zn.modulus r2 then PariGen.GIntMod (r1, Zn.add (r1, e1, e2))
          else let val g = FactorInt.gcd (Zn.modulus r1, Zn.modulus r2)
                   val r = Zn.make g
               in PariGen.GIntMod (r, Zn.add (r, Zn.ofInt (r, Zn.lift e1), Zn.ofInt (r, Zn.lift e2))) end
      | (PariGen.GIntMod (r, e), PariGen.GInt n) => PariGen.GIntMod (r, Zn.add (r, e, Zn.ofInt (r, n)))
      | (PariGen.GInt n, PariGen.GIntMod (r, e)) => PariGen.GIntMod (r, Zn.add (r, Zn.ofInt (r, n), e))
      | (PariGen.GIntMod (r, e), PariGen.GFrac q) => PariGen.GIntMod (r, Zn.add (r, e, ratToZn ("gAdd", r, q)))
      | (PariGen.GFrac q, PariGen.GIntMod (r, e)) => PariGen.GIntMod (r, Zn.add (r, ratToZn ("gAdd", r, q), e))
      | (PariGen.GFfElt (f1, e1), PariGen.GFfElt (f2, e2)) =>
          if sameFiniteField (f1, f2) then PariGen.GFfElt (f1, FiniteField.add (f1, e1, e2))
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gAdd", "finite field mismatch")
      | (PariGen.GFfElt (f, e), PariGen.GInt n) => PariGen.GFfElt (f, FiniteField.add (f, e, FiniteField.ofInt (f, n)))
      | (PariGen.GInt n, PariGen.GFfElt (f, e)) => PariGen.GFfElt (f, FiniteField.add (f, FiniteField.ofInt (f, n), e))
      | (PariGen.GPadic (f1, x1), PariGen.GPadic (f2, x2)) =>
          if Padic.prime f1 = Padic.prime f2 then PariGen.GPadic (f1, Padic.add (f1, x1, x2))
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gAdd", "p-adic prime mismatch")
      | (PariGen.GPadic (f, x), PariGen.GInt n) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in PariGen.GPadic (f, Padic.add (f, x, padicFromIntAtAbs (f, n, absP))) end
      | (PariGen.GInt n, PariGen.GPadic (f, x)) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in PariGen.GPadic (f, Padic.add (f, padicFromIntAtAbs (f, n, absP), x)) end
      | (PariGen.GPadic (f, x), PariGen.GFrac q) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in PariGen.GPadic (f, Padic.add (f, x, padicFromRatAtAbs (f, q, absP))) end
      | (PariGen.GFrac q, PariGen.GPadic (f, x)) =>
          let val absP = Padic.valuation x + Padic.relPrec x
          in PariGen.GPadic (f, Padic.add (f, padicFromRatAtAbs (f, q, absP), x)) end
      | (PariGen.GVec v1, PariGen.GVec v2) =>
          if Vector.length v1 <> Vector.length v2 then argErr ("gAdd", "vector length mismatch")
          else PariGen.GVec (Vector.tabulate (Vector.length v1, fn i => gAdd c (Vector.sub (v1, i), Vector.sub (v2, i))))
      | (PariGen.GCol v1, PariGen.GCol v2) =>
          if Vector.length v1 <> Vector.length v2 then argErr ("gAdd", "column length mismatch")
          else PariGen.GCol (Vector.tabulate (Vector.length v1, fn i => gAdd c (Vector.sub (v1, i), Vector.sub (v2, i))))
      | (PariGen.GMat m1, PariGen.GMat m2) =>
          let
            val (nr1, nc1) = matDims ("gAdd", m1)
            val (nr2, nc2) = matDims ("gAdd", m2)
          in
            if nr1 <> nr2 orelse nc1 <> nc2 then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.gAdd", "matrix dimension mismatch")
            else
              PariGen.GMat (Vector.tabulate (nr1, fn i =>
                let
                  val r1 = Vector.sub (m1, i)
                  val r2 = Vector.sub (m2, i)
                in
                  Vector.tabulate (nc1, fn j => gAdd c (Vector.sub (r1, j), Vector.sub (r2, j)))
                end))
          end
      | (PariGen.GMat m, s) =>
          let
            val (nr, nc) = matDims ("gAdd", m)
          in
            if nr <> nc then argErr ("gAdd", "cannot add scalar to non-square matrix")
            else if isZeroGen s then PariGen.GMat m
            else PariGen.GMat (Vector.tabulate (nr, fn i =>
              let val row = Vector.sub (m, i)
              in Vector.tabulate (nc, fn j =>
                if i = j then gAdd c (Vector.sub (row, j), s) else Vector.sub (row, j))
              end))
          end
      | (s, PariGen.GMat m) =>
          let
            val (nr, nc) = matDims ("gAdd", m)
          in
            if nr <> nc then argErr ("gAdd", "cannot add scalar to non-square matrix")
            else if isZeroGen s then PariGen.GMat m
            else PariGen.GMat (Vector.tabulate (nr, fn i =>
              let val row = Vector.sub (m, i)
              in Vector.tabulate (nc, fn j =>
                if i = j then gAdd c (s, Vector.sub (row, j)) else Vector.sub (row, j))
              end))
          end
      | (PariGen.GPolMod (v1, p1, m1), PariGen.GPolMod (v2, p2, m2)) =>
          if v1 = v2 andalso PariGen.equal (m1, m2) then
            let
              val sumP = gAdd c (p1, p2)
            in
              if isRatPolyGen sumP andalso isRatPolyGen m1 then
                let val (_, rp) = RatPoly.divRem (#2 (genToRatPoly "gAdd" sumP), #2 (genToRatPoly "gAdd" m1))
                in PariGen.GPolMod (v1, ratPolyToGen (v1, rp), m1) end
              else PariGen.GPolMod (v1, sumP, m1)
            end
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gAdd", "polmod mismatch")
      | (PariGen.GPolMod (v, p, m), s) =>
          let val sumP = gAdd c (p, s)
          in PariGen.GPolMod (v, sumP, m) end
      | (s, PariGen.GPolMod (v, p, m)) =>
          let val sumP = gAdd c (s, p)
          in PariGen.GPolMod (v, sumP, m) end
      | (PariGen.GSer (v1, val1, c1), PariGen.GSer (v2, val2, c2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariPart1.gAdd", "series variable mismatch")
          else
            let
              val rctx = genRingCtx c
              val s1 = PowerSeries.fromCoeffs rctx {valuation = val1, coeffs = c1}
              val s2 = PowerSeries.fromCoeffs rctx {valuation = val2, coeffs = c2}
              val res = PowerSeries.add rctx (s1, s2)
              val rv = PowerSeries.valuation res
              val rp = PowerSeries.relPrec res
            in
              PariGen.GSer (v1, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (res, rv + i)))
            end
      | (PariGen.GSer (v, valn, cs), PariGen.GPol (vp, pcs)) =>
          if v <> vp andalso Vector.length (trimPolyCoeffs pcs) > 0 then
            MathError.raiseError (MathError.RingMismatch, "PariPart1.gAdd", "variable mismatch")
          else
            let
              val endDeg = valn + Vector.length cs
              val minVal = Int.min (valn, 0)
              val newLen = if endDeg > minVal then endDeg - minVal else 0
              val () = MathBudget.checkSeriesTerms (#budget c, "PariPart1.gAdd", newLen)
              val raw = Vector.tabulate (newLen, fn i =>
                let
                  val deg = minVal + i
                  val x1 = if deg >= valn andalso deg < endDeg then Vector.sub (cs, deg - valn)
                           else PariGen.GInt (IntInf.fromInt 0)
                  val x2 = if deg >= 0 andalso deg < Vector.length pcs then Vector.sub (pcs, deg)
                           else PariGen.GInt (IntInf.fromInt 0)
                in
                  gAdd c (x1, x2)
                end)
              val (nv, ncs) = normalizeSerCoeffs (minVal, raw)
            in
              PariGen.GSer (v, nv, ncs)
            end
      | (PariGen.GPol (vp, pcs), PariGen.GSer (v, valn, cs)) =>
          gAdd c (PariGen.GSer (v, valn, cs), PariGen.GPol (vp, pcs))
      | (PariGen.GSer (v, valn, cs), s) =>
          gAdd c (PariGen.GSer (v, valn, cs), PariGen.GPol (v, Vector.fromList [s]))
      | (s, PariGen.GSer (v, valn, cs)) =>
          gAdd c (PariGen.GSer (v, valn, cs), PariGen.GPol (v, Vector.fromList [s]))
      | (PariGen.GRFrac (v1, n1, d1), PariGen.GRFrac (v2, n2, d2)) =>
          if v1 = v2 then PariGen.GRFrac (v1, gAdd c (gMul c (n1, d2), gMul c (n2, d1)), gMul c (d1, d2))
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gAdd", "variable mismatch")
      | (PariGen.GRFrac (v, n1, d1), s) =>
          PariGen.GRFrac (v, gAdd c (n1, gMul c (s, d1)), d1)
      | (s, PariGen.GRFrac (v, n2, d2)) =>
          PariGen.GRFrac (v, gAdd c (gMul c (s, d2), n2), d2)
      | (PariGen.GPol (v1, c1), PariGen.GPol (v2, c2)) =>
          if v1 = v2 then
            let
              val l1 = Vector.length c1
              val l2 = Vector.length c2
              val n = Int.max (l1, l2)
              val res = Vector.tabulate (n, fn i =>
                gAdd c (if i < l1 then Vector.sub (c1, i) else PariGen.GInt (IntInf.fromInt 0),
                        if i < l2 then Vector.sub (c2, i) else PariGen.GInt (IntInf.fromInt 0)))
            in
              PariGen.GPol (v1, trimPolyCoeffs res)
            end
          else
            let
              val t1 = trimPolyCoeffs c1
              val t2 = trimPolyCoeffs c2
            in
              if Vector.length t1 = 0 then PariGen.GPol (v2, t2)
              else if Vector.length t2 = 0 then PariGen.GPol (v1, t1)
              else if varHigherThan (c, v1, v2) then
                PariGen.GPol (v1, trimPolyCoeffs (Vector.tabulate (Vector.length t1, fn i =>
                  if i = 0 then gAdd c (Vector.sub (t1, 0), PariGen.GPol (v2, t2))
                  else Vector.sub (t1, i))))
              else
                PariGen.GPol (v2, trimPolyCoeffs (Vector.tabulate (Vector.length t2, fn i =>
                  if i = 0 then gAdd c (PariGen.GPol (v1, t1), Vector.sub (t2, 0))
                  else Vector.sub (t2, i))))
            end
      | (PariGen.GPol (v, cs), _) =>
          let
            val n = Int.max (1, Vector.length cs)
            val res = Vector.tabulate (n, fn i =>
              if i = 0 then gAdd c (if Vector.length cs > 0 then Vector.sub (cs, 0) else PariGen.GInt (IntInf.fromInt 0), b)
              else Vector.sub (cs, i))
          in
            PariGen.GPol (v, trimPolyCoeffs res)
          end
      | (_, PariGen.GPol (_, _)) => gAdd c (b, a)
      | _ =>
          if isComplexOnly a orelse isComplexOnly b then
            cballToGen (ComplexBall.add (#bitPrec c) (PariGen.toComplexBall (c, a), PariGen.toComplexBall (c, b)))
          else if isNumericReal a andalso isNumericReal b then
            PariGen.GReal (RealBall.add (#bitPrec c) (PariGen.toRealBall (c, a), PariGen.toRealBall (c, b)))
          else argErr ("gAdd", "incompatible types: " ^ PariGen.typeName a ^ ", " ^ PariGen.typeName b)

  and gSub (c : PariGen.ctx) (a : PariGen.gen, b : PariGen.gen) : PariGen.gen =
    gAdd c (a, gNeg c b)

  and gMul (c : PariGen.ctx) (a : PariGen.gen, b : PariGen.gen) : PariGen.gen =
    case (a, b) of
        (PariGen.GInf s1, PariGen.GInf s2) =>
          let val p1 = if s1 >= 0 then 1 else ~1
              val p2 = if s2 >= 0 then 1 else ~1
          in PariGen.GInf (p1 * p2) end
      | (PariGen.GInf s, _) =>
          if isNumericReal b then
            let val rb = PariGen.toRealBall (c, b)
            in if RealBall.containsZero rb then argErr ("gMul", "undefined 0 * oo")
               else PariGen.GInf ((if s >= 0 then 1 else ~1) * (if RealBall.isPositive rb then 1 else ~1))
            end
          else argErr ("gMul", "cannot multiply oo and " ^ PariGen.typeName b)
      | (_, PariGen.GInf s) => gMul c (PariGen.GInf s, a)
      | (PariGen.GInt x, PariGen.GInt y) => PariGen.GInt (IntInf.* (x, y))
      | (PariGen.GFrac x, PariGen.GFrac y) => ratToGen (Rational.* (x, y))
      | (PariGen.GInt x, PariGen.GFrac y) => ratToGen (Rational.* (Rational.fromIntInf x, y))
      | (PariGen.GFrac x, PariGen.GInt y) => ratToGen (Rational.* (x, Rational.fromIntInf y))
      | (PariGen.GIntMod (r1, e1), PariGen.GIntMod (r2, e2)) =>
          if Zn.modulus r1 = Zn.modulus r2 then PariGen.GIntMod (r1, Zn.mul (r1, e1, e2))
          else let val g = FactorInt.gcd (Zn.modulus r1, Zn.modulus r2)
                   val r = Zn.make g
               in PariGen.GIntMod (r, Zn.mul (r, Zn.ofInt (r, Zn.lift e1), Zn.ofInt (r, Zn.lift e2))) end
      | (PariGen.GIntMod (r, e), PariGen.GInt n) => PariGen.GIntMod (r, Zn.mul (r, e, Zn.ofInt (r, n)))
      | (PariGen.GInt n, PariGen.GIntMod (r, e)) => PariGen.GIntMod (r, Zn.mul (r, Zn.ofInt (r, n), e))
      | (PariGen.GIntMod (r, e), PariGen.GFrac q) => PariGen.GIntMod (r, Zn.mul (r, e, ratToZn ("gMul", r, q)))
      | (PariGen.GFrac q, PariGen.GIntMod (r, e)) => PariGen.GIntMod (r, Zn.mul (r, ratToZn ("gMul", r, q), e))
      | (PariGen.GFfElt (f1, e1), PariGen.GFfElt (f2, e2)) =>
          if sameFiniteField (f1, f2) then PariGen.GFfElt (f1, FiniteField.mul (f1, e1, e2))
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gMul", "finite field mismatch")
      | (PariGen.GFfElt (f, e), PariGen.GInt n) => PariGen.GFfElt (f, FiniteField.mul (f, e, FiniteField.ofInt (f, n)))
      | (PariGen.GInt n, PariGen.GFfElt (f, e)) => PariGen.GFfElt (f, FiniteField.mul (f, FiniteField.ofInt (f, n), e))
      | (PariGen.GPadic (f1, x1), PariGen.GPadic (f2, x2)) =>
          if Padic.prime f1 = Padic.prime f2 then PariGen.GPadic (f1, Padic.mul (f1, x1, x2))
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gMul", "p-adic prime mismatch")
      | (PariGen.GPadic (f, x), PariGen.GInt n) => padicMulInt (f, x, n)
      | (PariGen.GInt n, PariGen.GPadic (f, x)) => padicMulInt (f, x, n)
      | (PariGen.GPadic (f, x), PariGen.GFrac q) => padicMulRat (f, x, q)
      | (PariGen.GFrac q, PariGen.GPadic (f, x)) => padicMulRat (f, x, q)
      | (PariGen.GVec v1, PariGen.GCol v2) =>
          let
            val n = Vector.length v1
          in
            if n <> Vector.length v2 then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.gMul", "vector inner product dimension mismatch")
            else
              let
                fun loop i acc =
                  if i >= n then acc
                  else loop (i + 1) (gAdd c (acc, gMul c (Vector.sub (v1, i), Vector.sub (v2, i))))
              in
                loop 0 (PariGen.GInt (IntInf.fromInt 0))
              end
          end
      | (PariGen.GCol v1, PariGen.GVec v2) =>
          let
            val nr = Vector.length v1
            val nc = Vector.length v2
            val () = MathBudget.checkMatrixDim (#budget c, "PariPart1.gMul", nr, nc)
          in
            PariGen.GMat (Vector.tabulate (nr, fn i =>
              Vector.tabulate (nc, fn j => gMul c (Vector.sub (v1, i), Vector.sub (v2, j)))))
          end
      | (PariGen.GVec _, PariGen.GVec _) =>
          argErr ("gMul", "cannot multiply two row vectors")
      | (PariGen.GCol _, PariGen.GCol _) =>
          argErr ("gMul", "cannot multiply two column vectors")
      | (PariGen.GMat m1, PariGen.GMat m2) =>
          let
            val (nr1, nc1) = matDims ("gMul", m1)
            val (nr2, nc2) = matDims ("gMul", m2)
          in
            if nc1 <> nr2 then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.gMul", "matrix product dimension mismatch")
            else if nr1 = 0 orelse nc2 = 0 then PariGen.GMat (Vector.fromList [])
            else
              PariGen.GMat (Vector.tabulate (nr1, fn i =>
                let val row1 = Vector.sub (m1, i)
                in Vector.tabulate (nc2, fn j =>
                  let
                    fun dot k acc =
                      if k >= nc1 then acc
                      else dot (k + 1) (gAdd c (acc, gMul c (Vector.sub (row1, k), Vector.sub (Vector.sub (m2, k), j))))
                  in
                    dot 0 (PariGen.GInt (IntInf.fromInt 0))
                  end)
                end))
          end
      | (PariGen.GMat m, PariGen.GCol v) =>
          let
            val (nr, nc) = matDims ("gMul", m)
          in
            if nc <> Vector.length v then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.gMul", "matrix-column dimension mismatch")
            else
              PariGen.GCol (Vector.tabulate (nr, fn i =>
                let
                  val row = Vector.sub (m, i)
                  fun dot k acc =
                    if k >= nc then acc
                    else dot (k + 1) (gAdd c (acc, gMul c (Vector.sub (row, k), Vector.sub (v, k))))
                in
                  dot 0 (PariGen.GInt (IntInf.fromInt 0))
                end))
          end
      | (PariGen.GVec v, PariGen.GMat m) =>
          let
            val (nr, nc) = matDims ("gMul", m)
          in
            if Vector.length v <> nr then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.gMul", "row-matrix dimension mismatch")
            else
              PariGen.GVec (Vector.tabulate (nc, fn j =>
                let
                  fun dot k acc =
                    if k >= nr then acc
                    else dot (k + 1) (gAdd c (acc, gMul c (Vector.sub (v, k), Vector.sub (Vector.sub (m, k), j))))
                in
                  dot 0 (PariGen.GInt (IntInf.fromInt 0))
                end))
          end
      | (PariGen.GMat _, PariGen.GVec _) =>
          argErr ("gMul", "incompatible matrix and row vector multiplication")
      | (PariGen.GCol _, PariGen.GMat _) =>
          argErr ("gMul", "incompatible column vector and matrix multiplication")
      | (PariGen.GMat m, s) =>
          PariGen.GMat (Vector.map (Vector.map (fn x => gMul c (x, s))) m)
      | (s, PariGen.GMat m) =>
          PariGen.GMat (Vector.map (Vector.map (fn x => gMul c (s, x))) m)
      | (PariGen.GVec v, s) => PariGen.GVec (Vector.map (fn x => gMul c (x, s)) v)
      | (s, PariGen.GVec v) => PariGen.GVec (Vector.map (fn x => gMul c (s, x)) v)
      | (PariGen.GCol v, s) => PariGen.GCol (Vector.map (fn x => gMul c (x, s)) v)
      | (s, PariGen.GCol v) => PariGen.GCol (Vector.map (fn x => gMul c (s, x)) v)
      | (PariGen.GPolMod (v1, p1, m1), PariGen.GPolMod (v2, p2, m2)) =>
          if v1 = v2 andalso PariGen.equal (m1, m2) then
            let val prodP = gMul c (p1, p2)
            in
              if isRatPolyGen prodP andalso isRatPolyGen m1 then
                let val (_, rp) = RatPoly.divRem (#2 (genToRatPoly "gMul" prodP), #2 (genToRatPoly "gMul" m1))
                in PariGen.GPolMod (v1, ratPolyToGen (v1, rp), m1) end
              else PariGen.GPolMod (v1, prodP, m1)
            end
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gMul", "polmod mismatch")
      | (PariGen.GPolMod (v, p, m), s) =>
          let val prodP = gMul c (p, s)
          in
            if isRatPolyGen prodP andalso isRatPolyGen m then
              let val (_, rp) = RatPoly.divRem (#2 (genToRatPoly "gMul" prodP), #2 (genToRatPoly "gMul" m))
              in PariGen.GPolMod (v, ratPolyToGen (v, rp), m) end
            else PariGen.GPolMod (v, prodP, m)
          end
      | (s, PariGen.GPolMod (v, p, m)) => gMul c (PariGen.GPolMod (v, p, m), s)
      | (PariGen.GSer (v1, val1, c1), PariGen.GSer (v2, val2, c2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariPart1.gMul", "series variable mismatch")
          else
            let
              val rctx = genRingCtx c
              val s1 = PowerSeries.fromCoeffs rctx {valuation = val1, coeffs = c1}
              val s2 = PowerSeries.fromCoeffs rctx {valuation = val2, coeffs = c2}
              val res = PowerSeries.mul rctx (s1, s2)
              val rv = PowerSeries.valuation res
              val rp = PowerSeries.relPrec res
            in
              PariGen.GSer (v1, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (res, rv + i)))
            end
      | (PariGen.GSer (v, valn, cs), s) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => gMul c (x, s)) cs)
          in PariGen.GSer (v, nv, ncs) end
      | (s, PariGen.GSer (v, valn, cs)) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => gMul c (s, x)) cs)
          in PariGen.GSer (v, nv, ncs) end
      | (PariGen.GRFrac (v1, n1, d1), PariGen.GRFrac (v2, n2, d2)) =>
          if v1 = v2 then PariGen.GRFrac (v1, gMul c (n1, n2), gMul c (d1, d2))
          else MathError.raiseError (MathError.RingMismatch, "PariPart1.gMul", "variable mismatch")
      | (PariGen.GRFrac (v, n1, d1), s) => PariGen.GRFrac (v, gMul c (n1, s), d1)
      | (s, PariGen.GRFrac (v, n2, d2)) => PariGen.GRFrac (v, gMul c (s, n2), d2)
      | (PariGen.GPol (v1, c1), PariGen.GPol (v2, c2)) =>
          if v1 = v2 then
            let
              val tc1 = trimPolyCoeffs c1
              val tc2 = trimPolyCoeffs c2
              val l1 = Vector.length tc1
              val l2 = Vector.length tc2
            in
              if l1 = 0 orelse l2 = 0 then PariGen.GPol (v1, Vector.fromList [])
              else
                let
                  val () = MathBudget.checkDegree (#budget c, "PariPart1.gMul", l1 + l2 - 2)
                  val res = Vector.tabulate (l1 + l2 - 1, fn k =>
                    let
                      fun loop j acc =
                        if j > k then acc
                        else if j < l1 andalso (k - j) < l2 then
                          loop (j + 1) (gAdd c (acc, gMul c (Vector.sub (tc1, j), Vector.sub (tc2, k - j))))
                        else loop (j + 1) acc
                    in
                      loop 0 (PariGen.GInt (IntInf.fromInt 0))
                    end)
                in
                  PariGen.GPol (v1, trimPolyCoeffs res)
                end
            end
          else if varHigherThan (c, v1, v2) then
            PariGen.GPol (v1, trimPolyCoeffs (Vector.map (fn x => gMul c (x, b)) c1))
          else
            PariGen.GPol (v2, trimPolyCoeffs (Vector.map (fn x => gMul c (a, x)) c2))
      | (PariGen.GPol (v, cs), _) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => gMul c (x, b)) cs))
      | (_, PariGen.GPol (v, cs)) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => gMul c (a, x)) cs))
      | _ =>
          if isComplexOnly a orelse isComplexOnly b then
            cballToGen (ComplexBall.mul (#bitPrec c) (PariGen.toComplexBall (c, a), PariGen.toComplexBall (c, b)))
          else if isNumericReal a andalso isNumericReal b then
            PariGen.GReal (RealBall.mul (#bitPrec c) (PariGen.toRealBall (c, a), PariGen.toRealBall (c, b)))
          else argErr ("gMul", "incompatible types: " ^ PariGen.typeName a ^ ", " ^ PariGen.typeName b)

  and gInvOpt (c : PariGen.ctx) (a : PariGen.gen) : PariGen.gen option =
    case a of
        PariGen.GInt n =>
          if n = IntInf.fromInt 0 then NONE else SOME (ratToGen (Rational.inv (Rational.fromIntInf n)))
      | PariGen.GFrac r =>
          if Rational.isZero r then NONE else SOME (ratToGen (Rational.inv r))
      | PariGen.GReal x =>
          if RealBall.containsZero x then NONE else SOME (PariGen.GReal (RealBall.inv (#bitPrec c) x))
      | PariGen.GComplex z =>
          if ComplexBall.containsZero z then NONE else SOME (cballToGen (ComplexBall.inv (#bitPrec c) z))
      | PariGen.GIntMod (r, e) =>
          Option.map (fn invE => PariGen.GIntMod (r, invE)) (Zn.invOpt (r, e))
      | PariGen.GFfElt (f, e) =>
          if FiniteField.isZero e then NONE else SOME (PariGen.GFfElt (f, FiniteField.inv (f, e)))
      | PariGen.GPadic (f, x) =>
          if Padic.isZero x then NONE else SOME (PariGen.GPadic (f, Padic.inv (f, x)))
      | PariGen.GRFrac (v, n, d) =>
          if isZeroGen n then NONE else SOME (PariGen.GRFrac (v, d, n))
      | PariGen.GSer (v, valn, cs) =>
          let
            val (_, ncs) = normalizeSerCoeffs (valn, cs)
          in
            if Vector.length ncs = 0 then NONE
            else
              let
                val fctx = genFieldCtx c
                val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
                val invS = PowerSeries.inv fctx s
                val rv = PowerSeries.valuation invS
                val rp = PowerSeries.relPrec invS
              in
                SOME (PariGen.GSer (v, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (invS, rv + i))))
              end
          end
      | PariGen.GPolMod (v, p, m) =>
          if isRatPolyGen m andalso (isRatPolyGen p orelse Option.isSome (PariGen.toRatOpt p)) then
            let
              val (_, rp) = genToRatPoly "gInvOpt" p
              val (_, rm) = genToRatPoly "gInvOpt" m
              val {g, u, ...} = RatPoly.gcdExt (rp, rm)
            in
              if RatPoly.degree g = 0 andalso not (RatPoly.isZero g) then
                let
                  val invG = RatPoly.scale (Rational.inv (RatPoly.lead g), u)
                  val (_, rem) = RatPoly.divRem (invG, rm)
                in
                  SOME (PariGen.GPolMod (v, ratPolyToGen (v, rem), m))
                end
              else NONE
            end
          else NONE
      | PariGen.GMat m =>
          let
            val (nr, nc) = matDims ("gInvOpt", m)
          in
            if nr <> nc then NONE
            else if isRatMatGen a then
              Option.map ratMatToGen (RatMat.invOpt (genToRatMat "gInvOpt" a))
            else
              Option.map PariGen.GMat (MatCtx.invOpt (genFieldCtx c) m)
          end
      | _ => NONE

  and gDiv (c : PariGen.ctx) (a : PariGen.gen, b : PariGen.gen) : PariGen.gen =
    case (a, b) of
        (PariGen.GInt x, PariGen.GInt y) =>
          if y = IntInf.fromInt 0 then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else ratToGen (Rational.make (x, y))
      | (PariGen.GFrac x, PariGen.GFrac y) =>
          if Rational.isZero y then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else ratToGen (Rational./ (x, y))
      | (PariGen.GInt x, PariGen.GFrac y) =>
          if Rational.isZero y then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else ratToGen (Rational./ (Rational.fromIntInf x, y))
      | (PariGen.GFrac x, PariGen.GInt y) =>
          if y = IntInf.fromInt 0 then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else ratToGen (Rational./ (x, Rational.fromIntInf y))
      | (PariGen.GPadic (f1, x1), PariGen.GPadic (f2, x2)) =>
          if Padic.prime f1 <> Padic.prime f2 then
            MathError.raiseError (MathError.RingMismatch, "PariPart1.gDiv", "p-adic prime mismatch")
          else PariGen.GPadic (f1, Padic.divF (f1, x1, x2))
      | (PariGen.GPadic (f, x), PariGen.GInt n) => padicDivInt ("gDiv", f, x, n)
      | (PariGen.GPadic (f, x), PariGen.GFrac q) => padicDivRat ("gDiv", f, x, q)
      | (PariGen.GPol (v1, cs1), PariGen.GPol (v2, _)) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "polynomial division by zero")
          else if v1 = v2 then PariGen.GRFrac (v1, a, b)
          else if varHigherThan (c, v1, v2) then PariGen.GPol (v1, trimPolyCoeffs (Vector.map (fn x => gDiv c (x, b)) cs1))
          else PariGen.GRFrac (v2, PariGen.GPol (v2, Vector.fromList [a]), b)
      | (PariGen.GPol (v, cs), _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => gDiv c (x, b)) cs))
      | (PariGen.GRFrac (v1, n1, d1), PariGen.GRFrac (v2, n2, d2)) =>
          if v1 <> v2 then MathError.raiseError (MathError.RingMismatch, "PariPart1.gDiv", "variable mismatch")
          else if isZeroGen n2 then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else PariGen.GRFrac (v1, gMul c (n1, d2), gMul c (d1, n2))
      | (PariGen.GRFrac (v, n1, d1), _) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else PariGen.GRFrac (v, n1, gMul c (d1, b))
      | (_, PariGen.GPol (v, _)) =>
          if isZeroGen b then MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else PariGen.GRFrac (v, PariGen.GPol (v, Vector.fromList [a]), b)
      | _ =>
          if isZeroGen b then
            MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero")
          else if (isComplexOnly a orelse isComplexOnly b)
                  andalso (isComplexOnly a orelse isNumericReal a)
                  andalso (isComplexOnly b orelse isNumericReal b) then
            cballToGen (ComplexBall.divide (#bitPrec c) (PariGen.toComplexBall (c, a), PariGen.toComplexBall (c, b)))
          else if isNumericReal a andalso isNumericReal b then
            PariGen.GReal (RealBall.divide (#bitPrec c) (PariGen.toRealBall (c, a), PariGen.toRealBall (c, b)))
          else
            (case gInvOpt c b of
                 SOME invB => gMul c (a, invB)
               | NONE => MathError.raiseError (MathError.DivByZero, "PariPart1.gDiv", "division by zero or non-unit"))

  and genRingCtx (c : PariGen.ctx) : PariGen.gen RingCtx.ring_ctx = {
    name = "PARI_GEN",
    isCommutative = true,
    characteristic = IntInf.fromInt 0,
    zero = PariGen.GInt (IntInf.fromInt 0),
    one = PariGen.GInt (IntInf.fromInt 1),
    isZero = isZeroGen,
    equal = PariGen.equal,
    compare = gCmp c,
    toString = fn g => PariGen.formatGen (c, g),
    add = gAdd c,
    sub = gSub c,
    neg = gNeg c,
    mul = gMul c,
    fromInt = PariGen.GInt,
    invOpt = gInvOpt c
  }

  and genFieldCtx (c : PariGen.ctx) : PariGen.gen RingCtx.field_ctx = {
    ring = genRingCtx c,
    inv = fn g => case gInvOpt c g of SOME v => v
                    | NONE => MathError.raiseError (MathError.DivByZero, "PariPart1", "non-invertible element"),
    divF = gDiv c,
    fromRational = ratToGen
  }

  fun gOneFor (oper : string) (g : PariGen.gen) : PariGen.gen =
    case g of
        PariGen.GMat m =>
          let val (nr, nc) = matDims (oper, m)
          in
            if nr <> nc then argErr (oper, "matrix must be square")
            else intMatToGen (IntMat.identity nr)
          end
      | PariGen.GIntMod (r, _) => PariGen.GIntMod (r, Zn.ofInt (r, IntInf.fromInt 1))
      | PariGen.GFfElt (f, _) => PariGen.GFfElt (f, FiniteField.one f)
      | PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.fromInt (f, IntInf.fromInt 1, Int.max (1, Padic.relPrec x)))
      | PariGen.GPolMod (v, _, m) => PariGen.GPolMod (v, PariGen.GInt (IntInf.fromInt 1), m)
      | _ => PariGen.GInt (IntInf.fromInt 1)

  fun gPow (c : PariGen.ctx) (oper : string) (base : PariGen.gen, e : IntInf.int) : PariGen.gen =
    let
      val z0 = IntInf.fromInt 0
      val z1 = IntInf.fromInt 1
      val z2 = IntInf.fromInt 2
      val maxB = IntInf.fromInt (#maxBits (#budget c))
      fun checkIntBudget (x : IntInf.int, absE : IntInf.int) =
        let val ax = IntInf.abs x
        in
          if ax <= z1 then ()
          else if IntInf.> (IntInf.* (absE, IntInf.fromInt (Int.max (1, MathBits.bitLength ax))), maxB) then
            MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "exponent exceeds bit budget")
          else ()
        end
    in
      if e = z0 then gOneFor oper base
      else
        case base of
            PariGen.GInt x =>
              if x = z0 then
                if IntInf.< (e, z0) then
                  MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "division by zero")
                else PariGen.GInt z0
              else if x = z1 then PariGen.GInt z1
              else if x = IntInf.fromInt ~1 then
                PariGen.GInt (if IntInf.rem (e, z2) = z0 then z1 else IntInf.fromInt ~1)
              else
                let
                  val absE = IntInf.abs e
                  val () = checkIntBudget (x, absE)
                  val pVal = RingCtx.pow RingCtx.intRingCtx (x, absE)
                in
                  if IntInf.> (e, z0) then PariGen.GInt pVal
                  else ratToGen (Rational.make (z1, pVal))
                end
          | PariGen.GFrac r =>
              if Rational.isZero r then
                if IntInf.< (e, z0) then
                  MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "division by zero")
                else PariGen.GInt z0
              else
                let
                  val absE = IntInf.abs e
                  val () = checkIntBudget (Rational.num r, absE)
                  val () = checkIntBudget (Rational.den r, absE)
                  val ei = IntInf.toInt e handle Overflow => argErr (oper, "exponent out of range")
                in
                  ratToGen (Rational.pow (r, ei))
                end
          | PariGen.GReal x => PariGen.GReal (RealBall.powInt (#bitPrec c) (x, e))
          | PariGen.GComplex z => cballToGen (ComplexBall.powInt (#bitPrec c) (z, e))
          | PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.pow (f, x, e))
          | PariGen.GPol (v, cs) =>
              let
                val tcs = trimPolyCoeffs cs
                val deg = Vector.length tcs - 1
              in
                if IntInf.< (e, z0) then
                  if deg < 0 then
                    MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "division by zero")
                  else PariGen.GRFrac (v, PariGen.GPol (v, Vector.fromList [PariGen.GInt z1]),
                                       gPow c oper (PariGen.GPol (v, tcs), IntInf.~ e))
                else
                  let
                    val () =
                      if deg > 0 andalso IntInf.> (IntInf.* (e, IntInf.fromInt deg), IntInf.fromInt (#maxDegree (#budget c))) then
                        MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "polynomial power degree exceeds budget")
                      else ()
                  in
                    RingCtx.pow (genRingCtx c) (PariGen.GPol (v, tcs), e)
                  end
              end
          | _ =>
              if IntInf.< (e, z0) then
                (case gInvOpt c base of
                     SOME invB => gPow c oper (invB, IntInf.~ e)
                   | NONE => MathError.raiseError (MathError.DivByZero, "PariPart1." ^ oper, "non-invertible base"))
              else
                let
                  fun binPow (bCur, k, acc) =
                    if k = z0 then acc
                    else
                      let
                        val acc' = if IntInf.andb (k, z1) <> z0 then gMul c (acc, bCur) else acc
                        val k' = IntInf.~>> (k, 0w1)
                      in
                        if k' = z0 then acc'
                        else binPow (gMul c (bCur, bCur), k', acc')
                      end
                in
                  binPow (base, e, gOneFor oper base)
                end
    end

  (* ---- Combinatorics (21 functions) ---- *)

  fun bernfrac (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "bernfrac" (expect1 "bernfrac" xs)
    in ratToGen (Comb.bernFrac n) end

  fun bernpol (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, v) =
        case xs of
            [gn] => (asSmallInt "bernpol" gn, "x")
          | [gn, PariGen.GPol (vn, _)] => (asSmallInt "bernpol" gn, vn)
          | [gn, PariGen.GStr vn] => (asSmallInt "bernpol" gn, vn)
          | _ => argErr ("bernpol", "expected (n) or (n, var)")
    in
      ratPolyToGen (v, SpecialPoly.bernPol n)
    end

  fun bernreal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "bernreal" (expect1 "bernreal" xs)
    in PariGen.GReal (Comb.bernReal (#bitPrec c) n) end

  fun bernvec (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "bernvec" (expect1 "bernvec" xs)
    in PariGen.GVec (Vector.map ratToGen (Comb.bernVec n)) end

  fun binomial (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gn] => PariGen.GVec (Vector.map PariGen.GInt (Comb.binomialRow (asSmallInt "binomial" gn)))
      | [PariGen.GInt n, gk] =>
          PariGen.GInt (Comb.binomial (n, asSmallInt "binomial" gk))
      | [PariGen.GReal x, gk] =>
          PariGen.GReal (SpecialBall.binomialReal (#bitPrec c) (x, asSmallInt "binomial" gk))
      | [gn, gk] =>
          let
            val k = asSmallInt "binomial" gk
          in
            if k < 0 then PariGen.GInt (IntInf.fromInt 0)
            else if k = 0 then PariGen.GInt (IntInf.fromInt 1)
            else
              let
                val () = MathBudget.checkDegree (#budget c, "binomial", k)
                fun loop i acc =
                  if i >= k then gDiv c (acc, PariGen.GInt (Comb.factorial k))
                  else loop (i + 1) (gMul c (acc, gSub c (gn, PariGen.GInt (IntInf.fromInt i))))
              in
                loop 0 (PariGen.GInt (IntInf.fromInt 1))
              end
          end
      | _ => argErr ("binomial", "expected (n) or (n, k)")

  fun eulerfrac (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "eulerfrac" (expect1 "eulerfrac" xs)
    in PariGen.GInt (Comb.eulerFrac n) end

  fun eulerianpol (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, v) =
        case xs of
            [gn] => (asSmallInt "eulerianpol" gn, "x")
          | [gn, PariGen.GPol (vn, _)] => (asSmallInt "eulerianpol" gn, vn)
          | [gn, PariGen.GStr vn] => (asSmallInt "eulerianpol" gn, vn)
          | _ => argErr ("eulerianpol", "expected (n) or (n, var)")
    in
      intPolyToGen (v, SpecialPoly.eulerianPol n)
    end

  fun eulerpol (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, v) =
        case xs of
            [gn] => (asSmallInt "eulerpol" gn, "x")
          | [gn, PariGen.GPol (vn, _)] => (asSmallInt "eulerpol" gn, vn)
          | [gn, PariGen.GStr vn] => (asSmallInt "eulerpol" gn, vn)
          | _ => argErr ("eulerpol", "expected (n) or (n, var)")
    in
      ratPolyToGen (v, SpecialPoly.eulerPol n)
    end

  fun eulerreal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "eulerreal" (expect1 "eulerreal" xs)
    in PariGen.GReal (Comb.eulerReal (#bitPrec c) n) end

  fun eulervec (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "eulervec" (expect1 "eulervec" xs)
    in PariGen.GVec (Vector.map PariGen.GInt (Comb.eulerVec n)) end

  fun fibonacci (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "fibonacci" (expect1 "fibonacci" xs)
    in PariGen.GInt (Comb.fibonacci n) end

  fun hammingweight (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "hammingweight" xs of
        PariGen.GInt n => PariGen.GInt (IntInf.fromInt (MathBits.hammingWeight n))
      | PariGen.GVecSmall v =>
          let
            val cnt = Vector.foldl (fn (x, acc) => if x = 0 then acc else acc + 1) 0 v
          in PariGen.GInt (IntInf.fromInt cnt) end
      | PariGen.GVec v =>
          let
            val cnt = Vector.foldl (fn (g, acc) => if isZeroGen g then acc else acc + 1) 0 v
          in PariGen.GInt (IntInf.fromInt cnt) end
      | PariGen.GCol v =>
          let
            val cnt = Vector.foldl (fn (g, acc) => if isZeroGen g then acc else acc + 1) 0 v
          in PariGen.GInt (IntInf.fromInt cnt) end
      | PariGen.GMat m =>
          let
            val cnt = Vector.foldl (fn (row, acc) =>
              Vector.foldl (fn (g, a2) => if isZeroGen g then a2 else a2 + 1) acc row) 0 m
          in PariGen.GInt (IntInf.fromInt cnt) end
      | PariGen.GPol (_, cs) =>
          let
            val cnt = Vector.foldl (fn (g, acc) => if isZeroGen g then acc else acc + 1) 0 cs
          in PariGen.GInt (IntInf.fromInt cnt) end
      | _ => argErr ("hammingweight", "unsupported type")

  fun harmonic (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, r) =
        case xs of
            [gn] => (asSmallInt "harmonic" gn, 1)
          | [gn, gr] => (asSmallInt "harmonic" gn, asSmallInt "harmonic" gr)
          | _ => argErr ("harmonic", "expected (n) or (n, r)")
    in
      ratToGen (Comb.harmonic (n, r))
    end

  fun numbpart (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val n = asSmallInt "numbpart" (expect1 "numbpart" xs)
    in PariGen.GInt (Comb.numbPart n) end

  fun numtoperm (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, k) = expect2 "numtoperm" xs
      val p = Perm.numToPerm (asSmallInt "numtoperm" n, asInt "numtoperm" k)
    in
      PariGen.GVecSmall (Perm.toImages p)
    end

  fun parsePartBound (oper : string) (g : PariGen.gen) : int option * int option =
    case g of
        PariGen.GInt n => (SOME 1, SOME (IntInf.toInt n handle Overflow => argErr (oper, "bound overflow")))
      | PariGen.GVec v =>
          if Vector.length v = 2 then
            (SOME (asSmallInt oper (Vector.sub (v, 0))), SOME (asSmallInt oper (Vector.sub (v, 1))))
          else argErr (oper, "expected [min, max] bound vector")
      | _ => argErr (oper, "expected integer or [min, max]")

  fun parsePartOpts (oper : string) (xs : args) : int * Comb.part_opts =
    case xs of
        [gk] => (asSmallInt oper gk, Comb.unconstrainedPart)
      | [gk, ga] =>
          let val (minP, maxP) = parsePartBound oper ga
          in (asSmallInt oper gk, {minPart = minP, maxPart = maxP, minLen = NONE, maxLen = NONE}) end
      | [gk, ga, gn] =>
          let
            val (minP, maxP) = parsePartBound oper ga
            val (minL, maxL) = parsePartBound oper gn
          in (asSmallInt oper gk, {minPart = minP, maxPart = maxP, minLen = minL, maxLen = maxL}) end
      | _ => argErr (oper, "expected 1 to 3 arguments")

  fun partitions (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (k, opts) = parsePartOpts "partitions" xs
      val ps = Comb.partitions opts k
    in
      PariGen.GVec (Vector.fromList (List.map PariGen.GVecSmall ps))
    end

  fun permFromGen (oper : string) (g : PariGen.gen) : Perm.t =
    case g of
        PariGen.GVecSmall v => Perm.fromImages v
      | PariGen.GVec v => Perm.fromImages (Vector.map (asSmallInt oper) v)
      | PariGen.GCol v => Perm.fromImages (Vector.map (asSmallInt oper) v)
      | _ => argErr (oper, "expected permutation vector")

  fun permcycles (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val p = permFromGen "permcycles" (expect1 "permcycles" xs)
      val cs = Perm.cycles p
    in
      PariGen.GVec (Vector.fromList (List.map (fn cyc => PariGen.GVecSmall (Vector.fromList cyc)) cs))
    end

  fun permorder (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (Perm.order (permFromGen "permorder" (expect1 "permorder" xs)))

  fun permsign (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntInf.fromInt (Perm.sign (permFromGen "permsign" (expect1 "permsign" xs))))

  fun permtonum (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (Perm.permToNum (permFromGen "permtonum" (expect1 "permtonum" xs)))

  fun stirling (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, k, flag) =
        case xs of
            [gn, gk] => (asSmallInt "stirling" gn, asSmallInt "stirling" gk, 1)
          | [gn, gk, gf] => (asSmallInt "stirling" gn, asSmallInt "stirling" gk, asSmallInt "stirling" gf)
          | _ => argErr ("stirling", "expected (n, k) or (n, k, flag)")
    in
      if flag = 1 then PariGen.GInt (Comb.stirling1 (n, k))
      else if flag = 2 then PariGen.GInt (Comb.stirling2 (n, k))
      else argErr ("stirling", "flag must be 1 or 2")
    end

  (* ---- Conversions (62 Wave-B functions) ---- *)

  fun toVecElements (_ : string) (g : PariGen.gen) : PariGen.gen list =
    case g of
        PariGen.GVec v => Vector.foldr op :: [] v
      | PariGen.GCol v => Vector.foldr op :: [] v
      | PariGen.GList xs => xs
      | PariGen.GVecSmall v => Vector.foldr (fn (n, acc) => PariGen.GInt (IntInf.fromInt n) :: acc) [] v
      | PariGen.GPol (_, cs) =>
          let
            val tcs = trimPolyCoeffs cs
            val n = Vector.length tcs
          in
            List.tabulate (n, fn i => Vector.sub (tcs, n - 1 - i))
          end
      | PariGen.GSer (_, _, cs) => Vector.foldr op :: [] cs
      | PariGen.GMat m =>
          let
            val (nr, nc) = matDims ("toVecElements", m)
          in
            if nr = 0 then []
            else List.tabulate (nc, fn j => PariGen.GCol (Vector.tabulate (nr, fn i => Vector.sub (Vector.sub (m, i), j))))
          end
      | PariGen.GStr s => List.tabulate (String.size s, fn i => PariGen.GStr (String.str (String.sub (s, i))))
      | PariGen.GQfb q =>
          let val (a, b, cq) = Qfb.coeffs q
          in [PariGen.GInt a, PariGen.GInt b, PariGen.GInt cq] end
      | PariGen.GMap entries => [PariGen.GVec (Vector.fromList (List.map #1 entries)),
                                 PariGen.GVec (Vector.fromList (List.map #2 entries))]
      | _ => [g]

  fun resizeVec (c : PariGen.ctx, oper : string, elems : PariGen.gen list, nOpt : int option) : PariGen.gen vector =
    let
      val src = Vector.fromList elems
      val len = Vector.length src
    in
      case nOpt of
          NONE => src
        | SOME n =>
            if n = 0 then Vector.fromList []
            else
              let
                val kInf = IntInf.abs (IntInf.fromInt n)
                val maxLen = IntInf.fromInt (#maxBits (#budget c))
                val () =
                  if IntInf.> (kInf, maxLen) then
                    MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "vector length exceeds budget")
                  else ()
                val k = IntInf.toInt kInf
              in
                if n > 0 then
                  Vector.tabulate (k, fn i =>
                    if i < len then Vector.sub (src, i)
                    else PariGen.GInt (IntInf.fromInt 0))
                else
                  let
                    val pad = Int.max (0, k - len)
                  in
                    Vector.tabulate (k, fn i =>
                      if i < pad then PariGen.GInt (IntInf.fromInt 0)
                      else if i - pad < len then Vector.sub (src, i - pad)
                      else PariGen.GInt (IntInf.fromInt 0))
                  end
              end
    end

  fun vecConvHelper (c : PariGen.ctx) (oper : string) (revFlag : bool) (colFlag : bool) (xs : args) : PariGen.gen =
    let
      val (g, nOpt) =
        case xs of
            [] => (PariGen.GVec (Vector.fromList []), NONE)
          | [a] => (a, NONE)
          | [a, gn] => (a, SOME (asSmallInt oper gn))
          | _ => argErr (oper, "expected 0 to 2 arguments")
      val elems0 = toVecElements oper g
      val elems = if revFlag then List.rev elems0 else elems0
      val v = resizeVec (c, oper, elems, nOpt)
    in
      if colFlag then PariGen.GCol v else PariGen.GVec v
    end

  fun Vec (c : PariGen.ctx) (xs : args) : PariGen.gen = vecConvHelper c "Vec" false false xs
  fun Vecrev (c : PariGen.ctx) (xs : args) : PariGen.gen = vecConvHelper c "Vecrev" true false xs
  fun Col (c : PariGen.ctx) (xs : args) : PariGen.gen = vecConvHelper c "Col" false true xs
  fun Colrev (c : PariGen.ctx) (xs : args) : PariGen.gen = vecConvHelper c "Colrev" true true xs

  fun List (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GList []
      | [a] => PariGen.GList (asVecList "List" a)
      | _ => argErr ("List", "expected 0 or 1 arguments")

  fun sortDedup (c : PariGen.ctx) (xs : PariGen.gen list) : PariGen.gen list =
    let
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs0, [], acc) = List.revAppend (acc, xs0)
        | merge (x :: xs0, y :: ys0, acc) =
            case gCmp c (x, y) of
                LESS => merge (xs0, y :: ys0, x :: acc)
              | GREATER => merge (x :: xs0, ys0, y :: acc)
              | EQUAL => merge (xs0, ys0, x :: acc)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (left, right) = split (ls, [], [])
            in
              merge (msort left, msort right, [])
            end
    in
      msort xs
    end

  fun Set (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GVec (Vector.fromList [])
      | [a] => PariGen.GVec (Vector.fromList (sortDedup c (asVecList "Set" a)))
      | _ => argErr ("Set", "expected 0 or 1 arguments")

  fun Map (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GMap []
      | [PariGen.GMap m] => PariGen.GMap m
      | [PariGen.GMat m] =>
          let
            val entries = Vector.foldr (fn (row, acc) =>
              if Vector.length row = 2 then (Vector.sub (row, 0), Vector.sub (row, 1)) :: acc
              else argErr ("Map", "expected 2-column matrix")) [] m
          in
            PariGen.GMap entries
          end
      | [PariGen.GVec v] =>
          if Vector.length v = 0 then PariGen.GMap []
          else argErr ("Map", "expected empty vector or 2-column matrix")
      | _ => argErr ("Map", "expected 0 or 1 arguments")

  fun Mat (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GMat (Vector.fromList [])
      | [PariGen.GMat m] => PariGen.GMat m
      | [PariGen.GCol v] =>
          PariGen.GMat (Vector.map (fn x => Vector.fromList [x]) v)
      | [PariGen.GVec v] =>
          let
            val n = Vector.length v
          in
            if n = 0 then PariGen.GMat (Vector.fromList [])
            else
              case Vector.sub (v, 0) of
                  PariGen.GCol c0 =>
                    let
                      val nr = Vector.length c0
                      val cols = Vector.map (fn PariGen.GCol col =>
                                                if Vector.length col = nr then col
                                                else argErr ("Mat", "column lengths differ")
                                              | _ => argErr ("Mat", "mixed elements in Mat")) v
                    in
                      PariGen.GMat (Vector.tabulate (nr, fn i =>
                        Vector.tabulate (n, fn j => Vector.sub (Vector.sub (cols, j), i))))
                    end
                | PariGen.GVec r0 =>
                    let
                      val nc = Vector.length r0
                      val rows = Vector.map (fn PariGen.GVec row =>
                                                if Vector.length row = nc then row
                                                else argErr ("Mat", "row lengths differ")
                                              | _ => argErr ("Mat", "mixed elements in Mat")) v
                    in
                      PariGen.GMat rows
                    end
                | _ => PariGen.GMat (Vector.fromList [v])
          end
      | [g] => PariGen.GMat (Vector.fromList [Vector.fromList [g]])
      | _ => argErr ("Mat", "expected 0 or 1 arguments")

  fun Vecsmall (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val g = expect1 "Vecsmall" xs
      val elems = asVecList "Vecsmall" g
    in
      PariGen.GVecSmall (Vector.fromList (List.map (asSmallInt "Vecsmall") elems))
    end

  fun Str (c : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GStr (String.concat (List.map (fn PariGen.GStr s => s
                                             | g => PariGen.formatGen (c, g)) xs))

  fun Mod (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b) = expect2 "Mod" xs
    in
      case (a, b) of
          (PariGen.GInt x, PariGen.GInt m) =>
            let
              val mPos = IntInf.abs m
              val r = Zn.make mPos
            in
              PariGen.GIntMod (r, Zn.ofInt (r, x))
            end
        | (PariGen.GFrac q, PariGen.GInt m) =>
            let
              val mPos = IntInf.abs m
              val r = Zn.make mPos
              val numE = Zn.ofInt (r, Rational.num q)
              val denE = Zn.ofInt (r, Rational.den q)
            in
              case Zn.divOpt (r, numE, denE) of
                  SOME res => PariGen.GIntMod (r, res)
                | NONE => MathError.raiseError (MathError.DivByZero, "PariPart1.Mod", "denominator not invertible mod m")
            end
        | (PariGen.GIntMod (r1, e), PariGen.GInt m) =>
            let
              val mPos = IntInf.abs m
              val g = if mPos = IntInf.fromInt 0 then mPos else FactorInt.gcd (Zn.modulus r1, mPos)
              val r = Zn.make g
            in
              PariGen.GIntMod (r, Zn.ofInt (r, Zn.lift e))
            end
        | (PariGen.GPol (v, cs), PariGen.GInt m) =>
            PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => Mod c [x, PariGen.GInt m]) cs))
        | (PariGen.GSer (v, valn, cs), PariGen.GInt m) =>
            let
              val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => Mod c [x, PariGen.GInt m]) cs)
            in
              PariGen.GSer (v, nv, ncs)
            end
        | (PariGen.GRFrac (v, num, den), PariGen.GInt m) =>
            PariGen.GRFrac (v, Mod c [num, PariGen.GInt m], Mod c [den, PariGen.GInt m])
        | (PariGen.GVec v, PariGen.GInt m) =>
            PariGen.GVec (Vector.map (fn x => Mod c [x, PariGen.GInt m]) v)
        | (PariGen.GCol v, PariGen.GInt m) =>
            PariGen.GCol (Vector.map (fn x => Mod c [x, PariGen.GInt m]) v)
        | (PariGen.GMat mat, PariGen.GInt m) =>
            PariGen.GMat (Vector.map (Vector.map (fn x => Mod c [x, PariGen.GInt m])) mat)
        | (PariGen.GPol (va, csa), PariGen.GPol (vb, csb)) =>
            if va <> vb then MathError.raiseError (MathError.RingMismatch, "PariPart1.Mod", "polynomial variable mismatch")
            else if isRatPolyGen a andalso isRatPolyGen b then
              let
                val (_, pa) = genToRatPoly "Mod" a
                val (_, pb) = genToRatPoly "Mod" b
                val (_, remP) = RatPoly.divRem (pa, pb)
              in
                PariGen.GPolMod (va, ratPolyToGen (va, remP), b)
              end
            else
              let
                val (_, remP) = PolyCtx.divRem (genFieldCtx c) (trimPolyCoeffs csa, trimPolyCoeffs csb)
              in
                PariGen.GPolMod (va, PariGen.GPol (va, trimPolyCoeffs remP), b)
              end
        | (_, PariGen.GPol (v, csb)) =>
            let
              val tcs = trimPolyCoeffs csb
            in
              if Vector.length tcs = 0 then
                MathError.raiseError (MathError.DivByZero, "PariPart1.Mod", "polynomial division by zero")
              else if Vector.length tcs = 1 then
                PariGen.GPolMod (v, PariGen.GInt (IntInf.fromInt 0), b)
              else
                PariGen.GPolMod (v, a, b)
            end
        | _ => argErr ("Mod", "unsupported operands for Mod")
    end

  fun polFromGen (revOrder : bool) (xs : args) : PariGen.gen =
    let
      val (g, v) =
        case xs of
            [a] => (a, "x")
          | [a, PariGen.GPol (vn, _)] => (a, vn)
          | [a, PariGen.GStr vn] => (a, vn)
          | _ => argErr ("Pol", "expected (x) or (x, var)")
    in
      case g of
          PariGen.GPol (_, cs) => PariGen.GPol (v, trimPolyCoeffs cs)
        | PariGen.GSer (_, valn, cs) =>
            if valn < 0 then argErr ("Pol", "negative valuation series")
            else
              let
                val full = Vector.tabulate (valn + Vector.length cs, fn i =>
                  if i < valn then PariGen.GInt (IntInf.fromInt 0)
                  else Vector.sub (cs, i - valn))
              in
                PariGen.GPol (v, trimPolyCoeffs full)
              end
        | PariGen.GVec vec =>
            let
              val n = Vector.length vec
              val cs = if revOrder then vec
                       else Vector.tabulate (n, fn i => Vector.sub (vec, n - 1 - i))
            in
              PariGen.GPol (v, trimPolyCoeffs cs)
            end
        | PariGen.GCol vec =>
            let
              val n = Vector.length vec
              val cs = if revOrder then vec
                       else Vector.tabulate (n, fn i => Vector.sub (vec, n - 1 - i))
            in
              PariGen.GPol (v, trimPolyCoeffs cs)
            end
        | PariGen.GVecSmall vec =>
            let
              val n = Vector.length vec
              val cs = if revOrder then Vector.map (fn k => PariGen.GInt (IntInf.fromInt k)) vec
                       else Vector.tabulate (n, fn i => PariGen.GInt (IntInf.fromInt (Vector.sub (vec, n - 1 - i))))
            in
              PariGen.GPol (v, trimPolyCoeffs cs)
            end
        | _ =>
            if isZeroGen g then PariGen.GPol (v, Vector.fromList [])
            else PariGen.GPol (v, Vector.fromList [g])
    end

  fun Pol (_ : PariGen.ctx) (xs : args) : PariGen.gen = polFromGen false xs
  fun Polrev (_ : PariGen.ctx) (xs : args) : PariGen.gen = polFromGen true xs

  fun Qfb (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b, cq) = expect3 "Qfb" xs
    in
      PariGen.GQfb (Qfb.make (asInt "Qfb" a, asInt "Qfb" b, asInt "Qfb" cq))
    end

  fun Ser (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, v, dOpt) =
        case xs of
            [a] => (a, "x", NONE)
          | [a, PariGen.GPol (vn, _)] => (a, vn, NONE)
          | [a, PariGen.GPol (vn, _), gd] => (a, vn, SOME (asSmallInt "Ser" gd))
          | [a, PariGen.GStr vn] => (a, vn, NONE)
          | [a, PariGen.GStr vn, gd] => (a, vn, SOME (asSmallInt "Ser" gd))
          | _ => argErr ("Ser", "expected (x, [var], [d])")
      val d = Option.getOpt (dOpt, #seriesPrec c)
      val _ = MathBudget.checkSeriesTerms (#budget c, "Ser", d)
      fun fromSeq vec =
        let
          val n = Vector.length vec
          val outLen = case dOpt of SOME dd => dd | NONE => n
          val () = MathBudget.checkSeriesTerms (#budget c, "Ser", outLen)
          val raw = Vector.tabulate (outLen, fn i =>
            if i < n then Vector.sub (vec, i) else PariGen.GInt (IntInf.fromInt 0))
          val (nv, ncs) = normalizeSerCoeffs (0, raw)
        in
          PariGen.GSer (v, nv, ncs)
        end
    in
      case g of
          PariGen.GSer (_, valn, cs) =>
            let
              val (nv, ncs) = normalizeSerCoeffs (valn, cs)
              val keep = Int.min (d, Vector.length ncs)
            in
              PariGen.GSer (v, nv, Vector.tabulate (keep, fn i => Vector.sub (ncs, i)))
            end
        | PariGen.GPol (_, cs) =>
            let
              val ctx = genRingCtx c
              val ser = PowerSeries.fromPoly ctx (cs, d)
            in
              PariGen.GSer (v, PowerSeries.valuation ser,
                            Vector.tabulate (PowerSeries.relPrec ser, fn i =>
                              PowerSeries.coeff ctx (ser, PowerSeries.valuation ser + i)))
            end
        | PariGen.GRFrac (_, num, den) =>
            let
              val fctx = genFieldCtx c
              val numP = case num of PariGen.GPol (_, cs) => cs | _ => Vector.fromList [num]
              val denP = case den of PariGen.GPol (_, cs) => cs | _ => Vector.fromList [den]
              val rf = RatFunc.make fctx (numP, denP)
              val ser = PowerSeries.taylor fctx (rf, d)
              val valn = PowerSeries.valuation ser
              val rp = PowerSeries.relPrec ser
            in
              PariGen.GSer (v, valn, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (ser, valn + i)))
            end
        | PariGen.GVec vec => fromSeq vec
        | PariGen.GCol vec => fromSeq vec
        | PariGen.GVecSmall vec => fromSeq (Vector.map (fn n => PariGen.GInt (IntInf.fromInt n)) vec)
        | _ =>
            if isZeroGen g then PariGen.GSer (v, d, Vector.fromList [])
            else PariGen.GSer (v, 0, Vector.tabulate (d, fn i => if i = 0 then g else PariGen.GInt (IntInf.fromInt 0)))
    end

  fun binary (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val g = expect1 "binary" xs
    in
      case g of
          PariGen.GInt n =>
            PariGen.GVec (Vector.fromList (List.map (fn b => PariGen.GInt (IntInf.fromInt b)) (MathBits.binary n)))
        | _ => argErr ("binary", "expected t_INT")
    end

  fun bitand (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitand" xs
    in PariGen.GInt (IntInf.andb (asInt "bitand" a, asInt "bitand" b)) end

  fun bitor (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitor" xs
    in PariGen.GInt (IntInf.orb (asInt "bitor" a, asInt "bitor" b)) end

  fun bitxor (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitxor" xs
    in PariGen.GInt (IntInf.xorb (asInt "bitxor" a, asInt "bitxor" b)) end

  fun bitclear (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitclear" xs
    in PariGen.GInt (MathBits.bitClear (asInt "bitclear" a, asSmallInt "bitclear" b)) end

  fun bitflip (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitflip" xs
    in PariGen.GInt (MathBits.bitFlip (asInt "bitflip" a, asSmallInt "bitflip" b)) end

  fun bitset (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitset" xs
    in PariGen.GInt (MathBits.bitSet (asInt "bitset" a, asSmallInt "bitset" b)) end

  fun bittest (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bittest" xs
    in boolToGen (MathBits.bitTest (asInt "bittest" a, asSmallInt "bittest" b)) end

  fun bitneg (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [a] => PariGen.GInt (MathBits.bitNeg (asInt "bitneg" a, NONE))
      | [a, b] =>
          let val n = asSmallInt "bitneg" b
          in PariGen.GInt (MathBits.bitNeg (asInt "bitneg" a, if n < 0 then NONE else SOME n)) end
      | _ => argErr ("bitneg", "expected 1 or 2 arguments")

  fun bitnegimply (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "bitnegimply" xs
    in PariGen.GInt (MathBits.bitNegImply (asInt "bitnegimply" a, asInt "bitnegimply" b)) end

  fun bitprecision (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GReal x] =>
          if RealBall.isExact x then PariGen.GInt (IntInf.fromInt (#bitPrec c))
          else PariGen.GInt (IntInf.fromInt (RealBall.relAccuracyBits x))
      | [PariGen.GComplex z] =>
          if ComplexBall.isExact z then PariGen.GInt (IntInf.fromInt (#bitPrec c))
          else PariGen.GInt (IntInf.fromInt (ComplexBall.relAccuracyBits z))
      | [PariGen.GInt _] => PariGen.GInf 1
      | [PariGen.GFrac _] => PariGen.GInf 1
      | [x, gb] =>
          let
            val bits = asSmallInt "bitprecision" gb
            val () = MathBudget.checkBits (#budget c, "bitprecision", bits)
          in
            case x of
                PariGen.GComplex z =>
                  cballToGen (ComplexBall.rect (RealBall.fromBigFloat (BigFloat.round (bits, BigFloat.ToNearestEven, RealBall.mid (ComplexBall.re z))),
                                               RealBall.fromBigFloat (BigFloat.round (bits, BigFloat.ToNearestEven, RealBall.mid (ComplexBall.im z)))))
              | _ => PariGen.GReal (RealBall.fromBigFloat (BigFloat.round (bits, BigFloat.ToNearestEven, RealBall.mid (PariGen.toRealBall (c, x)))))
          end
      | _ => argErr ("bitprecision", "expected (x) or (x, n)")

  fun precision (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [g] =>
          let
            val bits =
              case g of
                  PariGen.GReal x =>
                    if RealBall.isExact x then #bitPrec c else RealBall.relAccuracyBits x
                | PariGen.GComplex z =>
                    if ComplexBall.isExact z then #bitPrec c else ComplexBall.relAccuracyBits z
                | PariGen.GInt _ => ~1
                | PariGen.GFrac _ => ~1
                | _ => #bitPrec c
          in
            if bits < 0 then PariGen.GInf 1
            else
              let
                val dInf = IntInf.quot (IntInf.* (IntInf.fromInt bits, IntInf.fromInt 30103), IntInf.fromInt 100000)
                val d = Int.max (1, IntInf.toInt dInf)
              in
                PariGen.GInt (IntInf.fromInt d)
              end
          end
      | [g, gd] =>
          let
            val digs = asSmallInt "precision" gd
          in
            if digs <= 0 then argErr ("precision", "precision digits must be positive")
            else
              let
                val bInf = IntInf.+ (IntInf.quot (IntInf.* (IntInf.fromInt digs, IntInf.fromInt 100000),
                                                  IntInf.fromInt 30103),
                                     IntInf.fromInt 1)
                val bits = IntInf.toInt bInf handle Overflow => (#maxBits (#budget c) + 1)
                val () = MathBudget.checkBits (#budget c, "precision", bits)
              in
                bitprecision c [g, PariGen.GInt (IntInf.fromInt bits)]
              end
          end
      | _ => argErr ("precision", "expected (x) or (x, n)")

  fun roundBigFloatHalfUp (bf : BigFloat.t) : IntInf.int =
    let
      val z0 = IntInf.fromInt 0
      val z1 = IntInf.fromInt 1
    in
      case BigFloat.toManExp bf of
          NONE => BigFloat.floor bf
        | SOME {man, exp} =>
            if IntInf.>= (exp, z0) then BigFloat.floor bf
            else
              let
                val sInf = IntInf.~ exp
                val bl = IntInf.fromInt (MathBits.bitLength (IntInf.abs man))
              in
                if IntInf.< (IntInf.- (bl, sInf), IntInf.fromInt ~1) then z0
                else
                  let
                    val s = IntInf.toInt sInf
                    val half = IntInf.<< (z1, Word.fromInt (s - 1))
                    val denom = IntInf.<< (z1, Word.fromInt s)
                  in
                    IntInf.div (IntInf.+ (man, half), denom)
                  end
              end
    end

  fun ceil (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "ceil" xs of
        PariGen.GInt n => PariGen.GInt n
      | PariGen.GFrac r => PariGen.GInt (Rational.ceil r)
      | PariGen.GReal x =>
          (case RealBall.ceil x of
               SOME n => PariGen.GInt n
             | NONE => PariGen.GInt (BigFloat.ceil (RealBall.mid x)))
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => ceil c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => ceil c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => ceil c [x])) m)
      | g => argErr ("ceil", "cannot take ceil of " ^ PariGen.typeName g)

  fun floor (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "floor" xs of
        PariGen.GInt n => PariGen.GInt n
      | PariGen.GFrac r => PariGen.GInt (Rational.floor r)
      | PariGen.GReal x =>
          (case RealBall.floor x of
               SOME n => PariGen.GInt n
             | NONE => PariGen.GInt (BigFloat.floor (RealBall.mid x)))
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => floor c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => floor c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => floor c [x])) m)
      | g => argErr ("floor", "cannot take floor of " ^ PariGen.typeName g)

  fun round (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "round" xs of
        PariGen.GInt n => PariGen.GInt n
      | PariGen.GFrac r =>
          PariGen.GInt (Rational.floor (Rational.+ (r, Rational.make (IntInf.fromInt 1, IntInf.fromInt 2))))
      | PariGen.GReal x =>
          if not (RealBall.isFinite x) then argErr ("round", "cannot round non-finite real")
          else PariGen.GInt (roundBigFloatHalfUp (RealBall.mid x))
      | PariGen.GComplex z =>
          let
            val re = ComplexBall.re z
            val im = ComplexBall.im z
          in
            if not (RealBall.isFinite re) orelse not (RealBall.isFinite im) then
              argErr ("round", "cannot round non-finite complex")
            else
              let
                val rn = roundBigFloatHalfUp (RealBall.mid re)
                val in0 = roundBigFloatHalfUp (RealBall.mid im)
              in
                if in0 = IntInf.fromInt 0 then PariGen.GInt rn
                else PariGen.GComplex (ComplexBall.rect (RealBall.fromIntInf rn, RealBall.fromIntInf in0))
              end
          end
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => round c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => round c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => round c [x])) m)
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => round c [x]) cs))
      | g => argErr ("round", "cannot round " ^ PariGen.typeName g)

  fun frac (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "frac" xs of
        PariGen.GPol _ => PariGen.GInt (IntInf.fromInt 0)
      | PariGen.GRFrac (v, num, den) =>
          if isRatPolyGen num andalso isRatPolyGen den then
            let
              val (_, pn) = genToRatPoly "frac" num
              val (_, pd) = genToRatPoly "frac" den
              val (_, remP) = RatPoly.divRem (pn, pd)
            in
              if RatPoly.isZero remP then PariGen.GInt (IntInf.fromInt 0)
              else PariGen.GRFrac (v, ratPolyToGen (v, remP), den)
            end
          else
            let
              val numCs = case num of PariGen.GPol (_, cs) => trimPolyCoeffs cs | _ => Vector.fromList [num]
              val denCs = case den of PariGen.GPol (_, cs) => trimPolyCoeffs cs | _ => Vector.fromList [den]
              val (_, remP) = PolyCtx.divRem (genFieldCtx c) (numCs, denCs)
              val tRem = trimPolyCoeffs remP
            in
              if Vector.length tRem = 0 then PariGen.GInt (IntInf.fromInt 0)
              else PariGen.GRFrac (v, PariGen.GPol (v, tRem), den)
            end
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => frac c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => frac c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => frac c [x])) m)
      | g => gSub c (g, floor c [g])

  fun centerlift (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "centerlift" xs of
        PariGen.GIntMod (r, e) => PariGen.GInt (Zn.centerLift (r, e))
      | PariGen.GPolMod (_, p, _) => centerlift c [p]
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => centerlift c [x]) cs))
      | PariGen.GSer (v, valn, cs) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => centerlift c [x]) cs)
          in PariGen.GSer (v, nv, ncs) end
      | PariGen.GRFrac (v, n, d) => PariGen.GRFrac (v, centerlift c [n], centerlift c [d])
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => centerlift c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => centerlift c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => centerlift c [x])) m)
      | PariGen.GList l => PariGen.GList (List.map (fn x => centerlift c [x]) l)
      | g => g

  fun lift (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "lift" xs of
        PariGen.GIntMod (_, e) => PariGen.GInt (Zn.lift e)
      | PariGen.GPadic (f, x) => ratToGen (Padic.lift (f, x))
      | PariGen.GFfElt (f, e) =>
          let
            val r = Zn.make (FiniteField.prime f)
            val cs = FiniteField.toCoeffs (f, e)
          in
            PariGen.GPol ("a", trimPolyCoeffs (Vector.map (fn k => PariGen.GIntMod (r, Zn.ofInt (r, k))) cs))
          end
      | PariGen.GPolMod (_, p, _) => p
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => lift c [x]) cs))
      | PariGen.GSer (v, valn, cs) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => lift c [x]) cs)
          in PariGen.GSer (v, nv, ncs) end
      | PariGen.GRFrac (v, n, d) => PariGen.GRFrac (v, lift c [n], lift c [d])
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => lift c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => lift c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => lift c [x])) m)
      | PariGen.GList l => PariGen.GList (List.map (fn x => lift c [x]) l)
      | g => g

  fun liftall (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "liftall" xs of
        PariGen.GIntMod (_, e) => PariGen.GInt (Zn.lift e)
      | PariGen.GPadic (f, x) => ratToGen (Padic.lift (f, x))
      | PariGen.GFfElt (f, e) =>
          PariGen.GPol ("a", trimPolyCoeffs (Vector.map PariGen.GInt (FiniteField.toCoeffs (f, e))))
      | PariGen.GPolMod (_, p, _) => liftall c [p]
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => liftall c [x]) cs))
      | PariGen.GSer (v, valn, cs) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => liftall c [x]) cs)
          in PariGen.GSer (v, nv, ncs) end
      | PariGen.GRFrac (v, n, d) => PariGen.GRFrac (v, liftall c [n], liftall c [d])
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => liftall c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => liftall c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => liftall c [x])) m)
      | PariGen.GList l => PariGen.GList (List.map (fn x => liftall c [x]) l)
      | g => g

  fun liftint (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "liftint" xs of
        PariGen.GIntMod (_, e) => PariGen.GInt (Zn.lift e)
      | PariGen.GPadic (f, x) => ratToGen (Padic.lift (f, x))
      | PariGen.GPolMod (v, p, m) => PariGen.GPolMod (v, liftint c [p], liftint c [m])
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => liftint c [x]) cs))
      | PariGen.GSer (v, valn, cs) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => liftint c [x]) cs)
          in PariGen.GSer (v, nv, ncs) end
      | PariGen.GRFrac (v, n, d) => PariGen.GRFrac (v, liftint c [n], liftint c [d])
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => liftint c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => liftint c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => liftint c [x])) m)
      | PariGen.GList l => PariGen.GList (List.map (fn x => liftint c [x]) l)
      | g => g

  fun liftpol (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "liftpol" xs of
        PariGen.GPolMod (_, p, _) => liftpol c [p]
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => liftpol c [x]) cs))
      | PariGen.GSer (v, valn, cs) =>
          let val (nv, ncs) = normalizeSerCoeffs (valn, Vector.map (fn x => liftpol c [x]) cs)
          in PariGen.GSer (v, nv, ncs) end
      | PariGen.GRFrac (v, n, d) => PariGen.GRFrac (v, liftpol c [n], liftpol c [d])
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => liftpol c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => liftpol c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => liftpol c [x])) m)
      | PariGen.GList l => PariGen.GList (List.map (fn x => liftpol c [x]) l)
      | g => g

  fun characteristic (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val z0 = IntInf.fromInt 0
      fun combine (a, b) =
        if a = z0 then b else if b = z0 then a else FactorInt.gcd (a, b)
      fun charOf g =
        case g of
            PariGen.GIntMod (r, _) => Zn.characteristic r
          | PariGen.GFfElt (f, _) => FiniteField.prime f
          | PariGen.GPolMod (_, p, m) => combine (charOf p, charOf m)
          | PariGen.GPol (_, cs) => Vector.foldl (fn (x, acc) => combine (acc, charOf x)) z0 cs
          | PariGen.GSer (_, _, cs) => Vector.foldl (fn (x, acc) => combine (acc, charOf x)) z0 cs
          | PariGen.GRFrac (_, n, d) => combine (charOf n, charOf d)
          | PariGen.GVec v => Vector.foldl (fn (x, acc) => combine (acc, charOf x)) z0 v
          | PariGen.GCol v => Vector.foldl (fn (x, acc) => combine (acc, charOf x)) z0 v
          | PariGen.GMat m =>
              Vector.foldl (fn (row, acc) => Vector.foldl (fn (x, a2) => combine (a2, charOf x)) acc row) z0 m
          | PariGen.GList l => List.foldl (fn (x, acc) => combine (acc, charOf x)) z0 l
          | _ => z0
    in
      PariGen.GInt (charOf (expect1 "characteristic" xs))
    end

  fun component (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (x, n) = expect2 "component" xs
      val idx = asSmallInt "component" n
      fun nth1 v =
        if idx < 1 orelse idx > Vector.length v then argErr ("component", "index out of range")
        else Vector.sub (v, idx - 1)
    in
      case x of
          PariGen.GVec v => nth1 v
        | PariGen.GCol v => nth1 v
        | PariGen.GVecSmall v =>
            if idx < 1 orelse idx > Vector.length v then argErr ("component", "index out of range")
            else PariGen.GInt (IntInf.fromInt (Vector.sub (v, idx - 1)))
        | PariGen.GList l =>
            if idx < 1 orelse idx > List.length l then argErr ("component", "index out of range")
            else List.nth (l, idx - 1)
        | PariGen.GMat m =>
            let
              val (nr, nc) = matDims ("component", m)
            in
              if idx < 1 orelse idx > nc then argErr ("component", "index out of range")
              else PariGen.GCol (Vector.tabulate (nr, fn i => Vector.sub (Vector.sub (m, i), idx - 1)))
            end
        | PariGen.GPol (_, cs) => nth1 (trimPolyCoeffs cs)
        | PariGen.GSer (_, _, cs) => nth1 cs
        | PariGen.GRFrac (_, num, den) =>
            if idx = 1 then num else if idx = 2 then den else argErr ("component", "index out of range")
        | PariGen.GIntMod (r, e) =>
            if idx = 1 then PariGen.GInt (Zn.modulus r)
            else if idx = 2 then PariGen.GInt (Zn.lift e)
            else argErr ("component", "index out of range")
        | PariGen.GPolMod (_, p, m) =>
            if idx = 1 then m else if idx = 2 then p else argErr ("component", "index out of range")
        | PariGen.GFrac q =>
            if idx = 1 then PariGen.GInt (Rational.num q)
            else if idx = 2 then PariGen.GInt (Rational.den q)
            else argErr ("component", "index out of range")
        | PariGen.GComplex z =>
            if idx = 1 then PariGen.GReal (ComplexBall.re z)
            else if idx = 2 then PariGen.GReal (ComplexBall.im z)
            else argErr ("component", "index out of range")
        | PariGen.GQfb q =>
            let val (a, b, cq) = Qfb.coeffs q
            in if idx = 1 then PariGen.GInt a
               else if idx = 2 then PariGen.GInt b
               else if idx = 3 then PariGen.GInt cq
               else argErr ("component", "index out of range")
            end
        | PariGen.GQuad (p, a, b) =>
            if idx = 1 then p else if idx = 2 then a else if idx = 3 then b
            else argErr ("component", "index out of range")
        | _ => argErr ("component", "unsupported type")
    end

  fun conj (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "conj" xs of
        PariGen.GComplex z => cballToGen (ComplexBall.conj z)
      | PariGen.GQuad (p, a, b) => PariGen.GQuad (p, a, gNeg c b)
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => conj c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => conj c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => conj c [x])) m)
      | PariGen.GPol (v, cs) => PariGen.GPol (v, Vector.map (fn x => conj c [x]) cs)
      | g => g

  fun denomIntOf (g : PariGen.gen) : IntInf.int =
    let
      val z1 = IntInf.fromInt 1
    in
      case g of
          PariGen.GInt _ => z1
        | PariGen.GFrac q => Rational.den q
        | PariGen.GPol _ =>
            if isRatPolyGen g then #2 (RatPoly.clearDenom (#2 (genToRatPoly "denominator" g)))
            else z1
        | PariGen.GVec v => Vector.foldl (fn (x, acc) => FactorInt.lcm (acc, denomIntOf x)) z1 v
        | PariGen.GCol v => Vector.foldl (fn (x, acc) => FactorInt.lcm (acc, denomIntOf x)) z1 v
        | PariGen.GMat m =>
            Vector.foldl (fn (row, acc) => Vector.foldl (fn (x, a2) => FactorInt.lcm (a2, denomIntOf x)) acc row) z1 m
        | _ => z1
    end

  fun numerator (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "numerator" xs of
        PariGen.GInt n => PariGen.GInt n
      | PariGen.GFrac q => PariGen.GInt (Rational.num q)
      | PariGen.GRFrac (_, n, _) => n
      | g as PariGen.GPol (v, _) =>
          if isRatPolyGen g then
            let val (p, _) = RatPoly.clearDenom (#2 (genToRatPoly "numerator" g))
            in intPolyToGen (v, p) end
          else g
      | g as PariGen.GVec _ => gMul c (g, PariGen.GInt (denomIntOf g))
      | g as PariGen.GCol _ => gMul c (g, PariGen.GInt (denomIntOf g))
      | g as PariGen.GMat _ => gMul c (g, PariGen.GInt (denomIntOf g))
      | g => g

  fun denominator (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "denominator" xs of
        PariGen.GInt _ => PariGen.GInt (IntInf.fromInt 1)
      | PariGen.GFrac q => PariGen.GInt (Rational.den q)
      | PariGen.GRFrac (_, _, d) => d
      | g as PariGen.GPol _ =>
          if isRatPolyGen g then
            let val (_, d) = RatPoly.clearDenom (#2 (genToRatPoly "denominator" g))
            in PariGen.GInt d end
          else PariGen.GInt (IntInf.fromInt 1)
      | g as PariGen.GVec _ => PariGen.GInt (denomIntOf g)
      | g as PariGen.GCol _ => PariGen.GInt (denomIntOf g)
      | g as PariGen.GMat _ => PariGen.GInt (denomIntOf g)
      | _ => PariGen.GInt (IntInf.fromInt 1)

  fun digits (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (x, b) =
        case xs of
            [gx] => (asInt "digits" gx, IntInf.fromInt 10)
          | [gx, gb] => (asInt "digits" gx, asInt "digits" gb)
          | _ => argErr ("digits", "expected (x) or (x, b)")
    in
      PariGen.GVec (Vector.fromList (List.map PariGen.GInt (MathBits.digits (x, b))))
    end

  fun fromdigits (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (v, b) =
        case xs of
            [gv] => (gv, IntInf.fromInt 10)
          | [gv, gb] => (gv, asInt "fromdigits" gb)
          | _ => argErr ("fromdigits", "expected (v) or (v, b)")
      val ds = List.map (asInt "fromdigits") (asVecList "fromdigits" v)
    in
      PariGen.GInt (MathBits.fromDigits (ds, b))
    end

  fun exponent (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      fun maxExpOpt (NONE, b) = b
        | maxExpOpt (a, NONE) = a
        | maxExpOpt (SOME x, SOME y) = SOME (if IntInf.> (x, y) then x else y)
      fun expOpt g =
        case g of
            PariGen.GInt n =>
              if n = IntInf.fromInt 0 then NONE
              else SOME (IntInf.fromInt (MathBits.bitLength (IntInf.abs n) - 1))
          | PariGen.GFrac q =>
              if Rational.isZero q then NONE
              else
                let
                  val a = IntInf.abs (Rational.num q)
                  val b = Rational.den q
                  val e0 = MathBits.bitLength a - MathBits.bitLength b
                  val e =
                    if e0 >= 0 then
                      if IntInf.< (a, IntInf.<< (b, Word.fromInt e0)) then e0 - 1 else e0
                    else
                      if IntInf.< (IntInf.<< (a, Word.fromInt (~e0)), b) then e0 - 1 else e0
                in
                  SOME (IntInf.fromInt e)
                end
          | PariGen.GReal x =>
              (case BigFloat.toManExp (RealBall.mid x) of
                   SOME {man, exp} =>
                     SOME (IntInf.+ (exp, IntInf.fromInt (MathBits.bitLength (IntInf.abs man) - 1)))
                 | NONE =>
                     if BigFloat.isZero (RealBall.mid x) then SOME (IntInf.fromInt (~(#bitPrec c)))
                     else argErr ("exponent", "non-finite real"))
          | PariGen.GComplex z =>
              maxExpOpt (expOpt (PariGen.GReal (ComplexBall.re z)),
                         expOpt (PariGen.GReal (ComplexBall.im z)))
          | PariGen.GVec v => Vector.foldl (fn (x, acc) => maxExpOpt (acc, expOpt x)) NONE v
          | PariGen.GCol v => Vector.foldl (fn (x, acc) => maxExpOpt (acc, expOpt x)) NONE v
          | PariGen.GMat m =>
              Vector.foldl (fn (row, acc) => Vector.foldl (fn (x, a2) => maxExpOpt (a2, expOpt x)) acc row) NONE m
          | PariGen.GPol (_, cs) => Vector.foldl (fn (x, acc) => maxExpOpt (acc, expOpt x)) NONE cs
          | _ => argErr ("exponent", "unsupported type for exponent")
    in
      case expOpt (expect1 "exponent" xs) of
          SOME e => PariGen.GInt e
        | NONE => PariGen.GInf ~1
    end

  fun imag (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "imag" xs of
        PariGen.GComplex z => PariGen.GReal (ComplexBall.im z)
      | PariGen.GInt _ => PariGen.GInt (IntInf.fromInt 0)
      | PariGen.GFrac _ => PariGen.GInt (IntInf.fromInt 0)
      | PariGen.GReal _ => PariGen.GReal RealBall.zero
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => imag c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => imag c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => imag c [x])) m)
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => imag c [x]) cs))
      | g => argErr ("imag", "unsupported type: " ^ PariGen.typeName g)

  fun real (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "real" xs of
        PariGen.GComplex z => PariGen.GReal (ComplexBall.re z)
      | PariGen.GInt n => PariGen.GInt n
      | PariGen.GFrac r => PariGen.GFrac r
      | PariGen.GReal x => PariGen.GReal x
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => real c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => real c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => real c [x])) m)
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs (Vector.map (fn x => real c [x]) cs))
      | g => argErr ("real", "unsupported type: " ^ PariGen.typeName g)

  fun norm (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "norm" xs of
        PariGen.GInt n => PariGen.GInt (IntInf.* (n, n))
      | PariGen.GFrac r => ratToGen (Rational.* (r, r))
      | PariGen.GReal x => PariGen.GReal (RealBall.sqr (#bitPrec c) x)
      | PariGen.GComplex z => PariGen.GReal (ComplexBall.absSq (#bitPrec c) z)
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => norm c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => norm c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => norm c [x])) m)
      | g => argErr ("norm", "unsupported type: " ^ PariGen.typeName g)

  fun length (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val n =
        case expect1 "length" xs of
            PariGen.GVec v => Vector.length v
          | PariGen.GCol v => Vector.length v
          | PariGen.GVecSmall v => Vector.length v
          | PariGen.GList l => List.length l
          | PariGen.GMap l => List.length l
          | PariGen.GMat m => if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0))
          | PariGen.GPol (_, cs) => Vector.length (trimPolyCoeffs cs)
          | PariGen.GSer (_, _, cs) => Vector.length cs
          | PariGen.GStr s => String.size s
          | _ => 1
    in
      PariGen.GInt (IntInf.fromInt n)
    end

  fun oo (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    (expect0 "oo" xs; PariGen.GInf 1)

  fun padicprec (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (x, p) = expect2 "padicprec" xs
      val pv = asInt "padicprec" p
      fun minOpt (NONE, b) = b
        | minOpt (a, NONE) = a
        | minOpt (SOME u, SOME v) = SOME (Int.min (u, v))
      fun scan g =
        case g of
            PariGen.GPadic (f, elem) =>
              if Padic.prime f = pv then SOME (Padic.valuation elem + Padic.relPrec elem)
              else MathError.raiseError (MathError.RingMismatch, "PariPart1.padicprec", "inconsistent p-adic prime")
          | PariGen.GPol (_, cs) => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE cs
          | PariGen.GSer (_, _, cs) => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE cs
          | PariGen.GRFrac (_, n, d) => minOpt (scan n, scan d)
          | PariGen.GPolMod (_, pp, m) => minOpt (scan pp, scan m)
          | PariGen.GVec v => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE v
          | PariGen.GCol v => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE v
          | PariGen.GMat m =>
              Vector.foldl (fn (row, acc) => Vector.foldl (fn (e, a2) => minOpt (a2, scan e)) acc row) NONE m
          | PariGen.GList l => List.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE l
          | _ => NONE
    in
      case scan x of
          SOME pr => PariGen.GInt (IntInf.fromInt pr)
        | NONE => PariGen.GInf 1
    end

  fun random (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val bound =
        case xs of
            [] => IntInf.<< (IntInf.fromInt 1, Word.fromInt 31)
          | [g] => asInt "random" g
          | _ => argErr ("random", "expected 0 or 1 arguments")
    in
      if bound <= IntInf.fromInt 0 then argErr ("random", "bound must be positive")
      else
        let
          val bits = MathBits.bitLength bound
          val words = Int.max (1, (bits + 63) div 64)
          fun draw 0 _ acc = acc
            | draw k rng acc =
                let val (w, rng') = Random.word64 rng
                in draw (k - 1) rng' (IntInf.+ (IntInf.<< (acc, 0w64), Word64.toLargeInt w)) end
          val raw = draw words (#rng c) (IntInf.fromInt 0)
        in
          PariGen.GInt (IntInf.mod (raw, bound))
        end
    end

  fun serchop (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, minDeg) =
        case xs of
            [a] => (a, 1)
          | [a, b] => (a, asSmallInt "serchop" b)
          | _ => argErr ("serchop", "expected (s) or (s, n)")
    in
      case gs of
          PariGen.GSer (v, valn, cs) =>
            let
              val rctx = genRingCtx c
              val s = PowerSeries.fromCoeffs rctx {valuation = valn, coeffs = cs}
              val s2 = PowerSeries.chop rctx (s, minDeg)
              val v2 = PowerSeries.valuation s2
              val rp = PowerSeries.relPrec s2
            in
              PariGen.GSer (v, v2, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (s2, v2 + i)))
            end
        | _ => argErr ("serchop", "expected t_SER")
    end

  fun serprec (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gv) = expect2 "serprec" xs
      val vName =
        case gv of
            PariGen.GPol (vn, _) => vn
          | PariGen.GStr vn => vn
          | _ => argErr ("serprec", "expected variable")
      fun minOpt (NONE, b) = b
        | minOpt (a, NONE) = a
        | minOpt (SOME u, SOME v) = SOME (Int.min (u, v))
      fun scan g =
        case g of
            PariGen.GSer (v, valn, cs) =>
              if v = vName then SOME (valn + Vector.length cs)
              else Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE cs
          | PariGen.GPol (_, cs) => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE cs
          | PariGen.GRFrac (_, n, d) => minOpt (scan n, scan d)
          | PariGen.GPolMod (_, p, m) => minOpt (scan p, scan m)
          | PariGen.GVec v => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE v
          | PariGen.GCol v => Vector.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE v
          | PariGen.GMat m =>
              Vector.foldl (fn (row, acc) => Vector.foldl (fn (e, a2) => minOpt (a2, scan e)) acc row) NONE m
          | PariGen.GList l => List.foldl (fn (e, acc) => minOpt (acc, scan e)) NONE l
          | _ => NONE
    in
      case scan gx of
          SOME pr => PariGen.GInt (IntInf.fromInt pr)
        | NONE => PariGen.GInf 1
    end

  fun simplify (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "simplify" xs of
        PariGen.GFrac q => ratToGen q
      | PariGen.GComplex z => cballToGen z
      | PariGen.GPol (v, cs) =>
          let val cs2 = trimPolyCoeffs (Vector.map (fn x => simplify c [x]) cs)
          in if Vector.length cs2 = 0 then PariGen.GInt (IntInf.fromInt 0)
             else if Vector.length cs2 = 1 then Vector.sub (cs2, 0)
             else PariGen.GPol (v, cs2)
          end
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => simplify c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => simplify c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => simplify c [x])) m)
      | g => g

  fun sizebyte (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val g = expect1 "sizebyte" xs
    in PariGen.GInt (IntInf.fromInt (8 + String.size (PariGen.formatGen (c, g)))) end

  fun sizedigit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "sizedigit" xs of
        PariGen.GInt n =>
          if n = IntInf.fromInt 0 then PariGen.GInt (IntInf.fromInt 0)
          else PariGen.GInt (IntInf.fromInt (String.size (IntInf.toString (IntInf.abs n))))
      | g => PariGen.GInt (IntInf.fromInt (String.size (PariGen.formatGen (c, g))))

  fun truncate (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "truncate" xs of
        PariGen.GSer (v, valn, cs) =>
          let
            val (nv, ncs) = normalizeSerCoeffs (valn, cs)
          in
            if Vector.length ncs = 0 then PariGen.GPol (v, Vector.fromList [])
            else if nv < 0 then argErr ("truncate", "negative valuation series")
            else
              let
                val full = Vector.tabulate (nv + Vector.length ncs, fn i =>
                  if i < nv then PariGen.GInt (IntInf.fromInt 0) else Vector.sub (ncs, i - nv))
              in
                PariGen.GPol (v, trimPolyCoeffs full)
              end
          end
      | PariGen.GPol (v, cs) => PariGen.GPol (v, trimPolyCoeffs cs)
      | PariGen.GRFrac (v, num, den) =>
          if isRatPolyGen num andalso isRatPolyGen den then
            let
              val (_, pn) = genToRatPoly "truncate" num
              val (_, pd) = genToRatPoly "truncate" den
              val (q, _) = RatPoly.divRem (pn, pd)
            in
              ratPolyToGen (v, q)
            end
          else
            let
              val numCs = case num of PariGen.GPol (_, cs) => trimPolyCoeffs cs | _ => Vector.fromList [num]
              val denCs = case den of PariGen.GPol (_, cs) => trimPolyCoeffs cs | _ => Vector.fromList [den]
              val (q, _) = PolyCtx.divRem (genFieldCtx c) (numCs, denCs)
            in
              PariGen.GPol (v, trimPolyCoeffs q)
            end
      | PariGen.GReal x =>
          (case RealBall.trunc x of
               SOME n => PariGen.GInt n
             | NONE => PariGen.GInt (BigFloat.trunc (RealBall.mid x)))
      | PariGen.GFrac q => PariGen.GInt (IntInf.quot (Rational.num q, Rational.den q))
      | PariGen.GInt n => PariGen.GInt n
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => truncate c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => truncate c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => truncate c [x])) m)
      | g => argErr ("truncate", "cannot truncate " ^ PariGen.typeName g)

  fun valuation (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      fun polyValInVar (vName : string) (g : PariGen.gen) : int option =
        case g of
            PariGen.GPol (v, cs) =>
              if v = vName then
                let
                  val n = Vector.length cs
                  fun firstNZ i =
                    if i >= n then NONE
                    else if isZeroGen (Vector.sub (cs, i)) then firstNZ (i + 1)
                    else SOME i
                in
                  firstNZ 0
                end
              else
                Vector.foldl (fn (e, acc) =>
                  case (acc, polyValInVar vName e) of
                      (NONE, b) => b
                    | (a, NONE) => a
                    | (SOME u, SOME w) => SOME (Int.min (u, w))) NONE cs
          | PariGen.GSer (v, valn, cs) =>
              if v = vName then
                let val (nv, ncs) = normalizeSerCoeffs (valn, cs)
                in if Vector.length ncs = 0 then NONE else SOME nv end
              else NONE
          | PariGen.GRFrac (v, n, d) =>
              if v = vName then
                (case (polyValInVar vName n, polyValInVar vName d) of
                     (SOME vn, SOME vd) => SOME (vn - vd)
                   | (NONE, _) => NONE
                   | (_, NONE) => MathError.raiseError (MathError.DivByZero, "PariPart1.valuation", "zero denominator"))
              else NONE
          | _ => if isZeroGen g then NONE else SOME 0
    in
      case xs of
          [PariGen.GPadic (_, x)] => PariGen.GInt (IntInf.fromInt (Padic.valuation x))
        | [PariGen.GSer (_, valn, cs)] =>
            let val (nv, _) = normalizeSerCoeffs (valn, cs)
            in PariGen.GInt (IntInf.fromInt nv) end
        | [PariGen.GPol (v, _)] =>
            (case polyValInVar v (hd xs) of
                 SOME k => PariGen.GInt (IntInf.fromInt k)
               | NONE => PariGen.GInf 1)
        | [gx, PariGen.GPol (vp, _)] =>
            (case polyValInVar vp gx of
                 SOME k => PariGen.GInt (IntInf.fromInt k)
               | NONE => PariGen.GInf 1)
        | [gx, PariGen.GStr vp] =>
            (case polyValInVar vp gx of
                 SOME k => PariGen.GInt (IntInf.fromInt k)
               | NONE => PariGen.GInf 1)
        | [gx, gp] =>
            let val p = asInt "valuation" gp
            in
              case gx of
                  PariGen.GInt n =>
                    (case MathBits.valuation (n, p) of
                         SOME (v, _) => PariGen.GInt (IntInf.fromInt v)
                       | NONE => PariGen.GInf 1)
                | PariGen.GFrac q =>
                    (case MathBits.valuationRat (q, p) of
                         SOME v => PariGen.GInt (IntInf.fromInt v)
                       | NONE => PariGen.GInf 1)
                | PariGen.GPadic (f, x) =>
                    if Padic.prime f = p then PariGen.GInt (IntInf.fromInt (Padic.valuation x))
                    else MathError.raiseError (MathError.RingMismatch, "PariPart1.valuation", "p-adic prime mismatch")
                | _ => argErr ("valuation", "expected integer, rational, polynomial, or p-adic")
            end
        | _ => argErr ("valuation", "expected (x) or (x, p)")
    end

  fun varhigher (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val name =
        case xs of
            [PariGen.GStr s] => s
          | [PariGen.GStr s, _] => s
          | _ => argErr ("varhigher", "expected string variable name")
    in
      PariGen.GPol (name, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
    end

  fun varlower (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val name =
        case xs of
            [PariGen.GStr s] => s
          | [PariGen.GStr s, _] => s
          | _ => argErr ("varlower", "expected string variable name")
    in
      PariGen.GPol (name, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
    end

  fun variable (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GPol ("x", Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
      | [PariGen.GPol (v, _)] => PariGen.GPol (v, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
      | [PariGen.GSer (v, _, _)] => PariGen.GPol (v, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
      | [PariGen.GRFrac (v, _, _)] => PariGen.GPol (v, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
      | [PariGen.GPolMod (v, _, _)] => PariGen.GPol (v, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])
      | [_] => PariGen.GInt (IntInf.fromInt 0)
      | _ => argErr ("variable", "expected 0 or 1 arguments")

  fun variables (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      fun collect g acc =
        case g of
            PariGen.GPol (v, cs) =>
              let val acc1 = if List.exists (fn s => s = v) acc then acc else v :: acc
              in Vector.foldl (fn (x, a) => collect x a) acc1 cs end
          | PariGen.GSer (v, _, cs) =>
              let val acc1 = if List.exists (fn s => s = v) acc then acc else v :: acc
              in Vector.foldl (fn (x, a) => collect x a) acc1 cs end
          | PariGen.GRFrac (v, n, d) =>
              let val acc1 = if List.exists (fn s => s = v) acc then acc else v :: acc
              in collect d (collect n acc1) end
          | PariGen.GPolMod (v, p, m) =>
              let val acc1 = if List.exists (fn s => s = v) acc then acc else v :: acc
              in collect m (collect p acc1) end
          | PariGen.GVec v => Vector.foldl (fn (x, a) => collect x a) acc v
          | PariGen.GCol v => Vector.foldl (fn (x, a) => collect x a) acc v
          | PariGen.GMat m => Vector.foldl (fn (r, a) => Vector.foldl (fn (x, a2) => collect x a2) a r) acc m
          | PariGen.GList l => List.foldl (fn (x, a) => collect x a) acc l
          | _ => acc
      val vars =
        case xs of
            [] => []
          | [g] => List.rev (collect g [])
          | _ => argErr ("variables", "expected 0 or 1 arguments")
    in
      PariGen.GVec (Vector.fromList (List.map (fn v => PariGen.GPol (v, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)])) vars))
    end

  (* ---- Member accessors (Wave-B subset, 7 functions) ---- *)

  fun m_mod (c : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GIntMod (r, _) => PariGen.GInt (Zn.modulus r)
      | PariGen.GPolMod (_, _, m) => m
      | PariGen.GPadic (f, e) =>
          let
            val p = Padic.prime f
            val k = Padic.relPrec e
          in
            if k <= 0 then PariGen.GInt (IntInf.fromInt 1)
            else gPow c "m_mod" (PariGen.GInt p, IntInf.fromInt k)
          end
      | PariGen.GFfElt (f, _) =>
          let
            val p = FiniteField.prime f
            val cs = FiniteField.modulusPoly f
            val r = Zn.make p
          in
            PariGen.GPol ("a", Vector.map (fn c => PariGen.GIntMod (r, Zn.ofInt (r, c))) cs)
          end
      | PariGen.GZnStar g => PariGen.GInt (ZnStar.modulus g)
      | _ => argErr ("m_mod", "object has no .mod member")

  fun m_p (_ : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GPadic (f, _) => PariGen.GInt (Padic.prime f)
      | PariGen.GFfElt (f, _) => PariGen.GInt (FiniteField.prime f)
      | PariGen.GIntMod (r, _) => PariGen.GInt (Zn.modulus r)
      | _ => argErr ("m_p", "object has no .p member")

  fun m_cyc (_ : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GZnStar g =>
          PariGen.GVec (Vector.fromList (List.map PariGen.GInt (List.rev (AbelianGroup.invariants (ZnStar.abelianGroup g)))))
      | _ => argErr ("m_cyc", "object has no .cyc member")

  fun m_gen (_ : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GZnStar g =>
          let
            val r = Zn.make (ZnStar.modulus g)
          in
            PariGen.GVec (Vector.fromList (List.map (fn gi => PariGen.GIntMod (r, Zn.ofInt (r, gi))) (List.rev (ZnStar.gens g))))
          end
      | _ => argErr ("m_gen", "object has no .gen member")

  fun m_no (_ : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GZnStar g => PariGen.GInt (AbelianGroup.order (ZnStar.abelianGroup g))
      | _ => argErr ("m_no", "object has no .no member")

  fun m_orders (_ : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GZnStar g =>
          PariGen.GVec (Vector.fromList (List.map PariGen.GInt (List.rev (AbelianGroup.invariants (ZnStar.abelianGroup g)))))
      | _ => argErr ("m_orders", "object has no .orders member")

  fun m_group (c : PariGen.ctx) (x : PariGen.gen) : PariGen.gen =
    case x of
        PariGen.GZnStar _ => PariGen.GVec (Vector.fromList [m_no c x, m_cyc c x, m_gen c x])
      | _ => argErr ("m_group", "object has no .group member")

  (* ---- Operators (21 Wave-B functions) ---- *)

  fun bestappr (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gx] =>
          ratToGen (BallAnalysis.bestAppr (PariGen.toRealBall (c, gx), IntInf.fromInt 1000000))
      | [gx, gb] =>
          ratToGen (BallAnalysis.bestAppr (PariGen.toRealBall (c, gx), asInt "bestappr" gb))
      | _ => argErr ("bestappr", "expected (x) or (x, B)")

  fun bestapprPade (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gbOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, b] => (a, SOME (asSmallInt "bestapprPade" b))
          | _ => argErr ("bestapprPade", "expected (x) or (x, B)")
    in
      case gx of
          PariGen.GSer (v, valn, cs) =>
            if valn < 0 then argErr ("bestapprPade", "negative valuation series")
            else
              let
                val len = valn + Vector.length cs
                val rats = Vector.tabulate (len, fn i =>
                  if i < valn then Rational.zero
                  else asRat "bestapprPade" (Vector.sub (cs, i - valn)))
                val denDeg = case gbOpt of SOME b => b | NONE => len div 2
                val numDeg = Int.max (0, len - 1 - denDeg)
                val (numP, denP) = RatFunc.bestApprPade {series = rats, numDeg = numDeg, denDeg = denDeg}
              in
                PariGen.GRFrac (v, ratPolyToGen (v, numP), ratPolyToGen (v, denP))
              end
        | _ => argErr ("bestapprPade", "expected t_SER")
    end

  fun findIntModPolyMod (cs : PariGen.gen vector) : IntInf.int option =
    let
      fun go i =
        if i >= Vector.length cs then NONE
        else
          case Vector.sub (cs, i) of
              PariGen.GIntMod (r, _) => SOME (Zn.modulus r)
            | _ => go (i + 1)
    in
      go 0
    end

  fun genToZnPoly (oper : string) (r : Zn.ring, vExpect : string option, g : PariGen.gen) : string * Zn.elem vector =
    let
      val m = Zn.modulus r
      fun coeffToZn x =
        case x of
            PariGen.GInt k => Zn.ofInt (r, k)
          | PariGen.GIntMod (r2, e) =>
              let val m2 = Zn.modulus r2
              in
                if m2 = m orelse IntInf.rem (m2, m) = IntInf.fromInt 0 then Zn.ofInt (r, Zn.lift e)
                else MathError.raiseError (MathError.RingMismatch, "PariPart1." ^ oper, "incompatible modular coefficients")
              end
          | PariGen.GFrac q => ratToZn (oper, r, q)
          | _ => argErr (oper, "expected integer or t_INTMOD polynomial coefficients")
    in
      case g of
          PariGen.GPol (v, cs) =>
            let
              val _ =
                case vExpect of
                    SOME ve => if ve <> v andalso Vector.length cs > 1 then
                                 argErr (oper, "incompatible polynomial variables")
                               else ()
                  | NONE => ()
              val zcs = Vector.map coeffToZn cs
            in
              (v, PolyCtx.normalize (Zn.ringCtx r) zcs)
            end
        | _ =>
            let
              val v = Option.getOpt (vExpect, "x")
              val c0 = coeffToZn g
            in
              (v, if Zn.isZero c0 then Vector.fromList [] else Vector.fromList [c0])
            end
    end

  fun znPolyToGen (r : Zn.ring, v : string, p : Zn.elem vector) : PariGen.gen =
    PariGen.GPol (v, Vector.map (fn e => PariGen.GIntMod (r, e)) (PolyCtx.normalize (Zn.ringCtx r) p))

  fun modPolyCtxPair (oper : string, a : PariGen.gen, b : PariGen.gen)
      : (Zn.ring * Zn.elem RingCtx.field_ctx * string) option =
    let
      val ma = case a of PariGen.GPol (_, cs) => findIntModPolyMod cs | PariGen.GIntMod (r, _) => SOME (Zn.modulus r) | _ => NONE
      val mb = case b of PariGen.GPol (_, cs) => findIntModPolyMod cs | PariGen.GIntMod (r, _) => SOME (Zn.modulus r) | _ => NONE
      val v = case (a, b) of (PariGen.GPol (va, _), _) => va | (_, PariGen.GPol (vb, _)) => vb | _ => "x"
    in
      case (ma, mb) of
          (NONE, NONE) => NONE
        | (SOME p, NONE) =>
            let val r = Zn.make p
            in case Zn.fieldCtxOpt r of
                   SOME fc => SOME (r, fc, v)
                 | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1." ^ oper, "polynomial modulus must be prime")
            end
        | (NONE, SOME p) =>
            let val r = Zn.make p
            in case Zn.fieldCtxOpt r of
                   SOME fc => SOME (r, fc, v)
                 | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1." ^ oper, "polynomial modulus must be prime")
            end
        | (SOME p1, SOME p2) =>
            let
              val p = FactorInt.gcd (p1, p2)
              val r = Zn.make p
            in
              case Zn.fieldCtxOpt r of
                  SOME fc => SOME (r, fc, v)
                | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1." ^ oper, "polynomial modulus must be prime")
            end
    end

  fun polyContent (oper : string) (g : PariGen.gen) : PariGen.gen =
    case g of
        PariGen.GPol (_, cs) =>
          if Vector.length cs = 0 then PariGen.GInt (IntInf.fromInt 0)
          else if isIntPolyGen g then PariGen.GInt (IntPoly.content (#2 (genToIntPoly oper g)))
          else if isRatPolyGen g then
            let val (p, d) = RatPoly.clearDenom (#2 (genToRatPoly oper g))
            in ratToGen (Rational.make (IntPoly.content p, d)) end
          else PariGen.GInt (IntInf.fromInt 1)
      | PariGen.GInt n => PariGen.GInt (IntInf.abs n)
      | PariGen.GFrac q => ratToGen (Rational.abs q)
      | _ => argErr (oper, "unsupported content type")

  fun gcd (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GMat m] =>
          Vector.foldl (fn (row, acc) =>
            Vector.foldl (fn (x, a) => gcd c [a, x]) acc row) (PariGen.GInt (IntInf.fromInt 0)) m
      | [gv] =>
          List.foldl (fn (x, acc) => gcd c [acc, x]) (PariGen.GInt (IntInf.fromInt 0)) (asVecList "gcd" gv)
      | [a, b] =>
          if isZeroGen a then
            (case b of
                 PariGen.GInt y => PariGen.GInt (IntInf.abs y)
               | PariGen.GFrac q => ratToGen (Rational.abs q)
               | _ => b)
          else if isZeroGen b then
            (case a of
                 PariGen.GInt x => PariGen.GInt (IntInf.abs x)
               | PariGen.GFrac q => ratToGen (Rational.abs q)
               | _ => a)
          else
            (case (a, b) of
                 (PariGen.GInt x, PariGen.GInt y) => PariGen.GInt (FactorInt.gcd (x, y))
               | (PariGen.GFrac x, PariGen.GInt y) =>
                   let val gNum = FactorInt.gcd (Rational.num x, y)
                   in ratToGen (Rational.make (gNum, Rational.den x)) end
               | (PariGen.GInt x, PariGen.GFrac y) =>
                   let val gNum = FactorInt.gcd (x, Rational.num y)
                   in ratToGen (Rational.make (gNum, Rational.den y)) end
               | (PariGen.GFrac x, PariGen.GFrac y) =>
                   let
                     val gNum = FactorInt.gcd (Rational.num x, Rational.num y)
                     val lDen = FactorInt.lcm (Rational.den x, Rational.den y)
                   in
                     ratToGen (Rational.make (gNum, lDen))
                   end
               | (PariGen.GInt _, PariGen.GPol _) => gcd c [a, polyContent "gcd" b]
               | (PariGen.GPol _, PariGen.GInt _) => gcd c [polyContent "gcd" a, b]
               | (PariGen.GFrac _, PariGen.GPol _) => gcd c [a, polyContent "gcd" b]
               | (PariGen.GPol _, PariGen.GFrac _) => gcd c [polyContent "gcd" a, b]
               | (PariGen.GPol (va, csa), PariGen.GPol (vb, csb)) =>
                   if va <> vb andalso Vector.length csa > 1 andalso Vector.length csb > 1 then
                     gcd c [polyContent "gcd" a, polyContent "gcd" b]
                   else
                     (case modPolyCtxPair ("gcd", a, b) of
                          SOME (r, fc, v) =>
                            let
                              val (_, pa) = genToZnPoly "gcd" (r, SOME v, a)
                              val (_, pb) = genToZnPoly "gcd" (r, SOME v, b)
                            in
                              znPolyToGen (r, v, PolyCtx.gcd fc (pa, pb))
                            end
                        | NONE =>
                            if isIntPolyGen a andalso isIntPolyGen b then
                              let
                                val v = if Vector.length csa > 1 then va else vb
                                val (_, pa) = genToIntPoly "gcd" a
                                val (_, pb) = genToIntPoly "gcd" b
                              in
                                intPolyToGen (v, IntPoly.gcd (pa, pb))
                              end
                            else if isRatPolyGen a andalso isRatPolyGen b then
                              let
                                val v = if Vector.length csa > 1 then va else vb
                                val (_, pa) = genToRatPoly "gcd" a
                                val (_, pb) = genToRatPoly "gcd" b
                              in
                                ratPolyToGen (v, RatPoly.gcd (pa, pb))
                              end
                            else argErr ("gcd", "unsupported polynomial coefficients"))
               | _ =>
                   (case modPolyCtxPair ("gcd", a, b) of
                        SOME (r, fc, v) =>
                          let
                            val (_, pa) = genToZnPoly "gcd" (r, SOME v, a)
                            val (_, pb) = genToZnPoly "gcd" (r, SOME v, b)
                          in
                            znPolyToGen (r, v, PolyCtx.gcd fc (pa, pb))
                          end
                      | NONE => argErr ("gcd", "unsupported types")))
      | _ => argErr ("gcd", "expected 1 or 2 arguments")

  fun gcdext (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b) = expect2 "gcdext" xs
    in
      case (a, b) of
          (PariGen.GInt x, PariGen.GInt y) =>
            let val {g, u, v} = FactorInt.gcdExt (x, y)
            in PariGen.GVec (Vector.fromList [PariGen.GInt u, PariGen.GInt v, PariGen.GInt g]) end
        | _ =>
            (case modPolyCtxPair ("gcdext", a, b) of
                 SOME (r, fc, v) =>
                   let
                     val (_, pa) = genToZnPoly "gcdext" (r, SOME v, a)
                     val (_, pb) = genToZnPoly "gcdext" (r, SOME v, b)
                     val {g, u, v = vv} = PolyCtx.gcdExt fc (pa, pb)
                   in
                     PariGen.GVec (Vector.fromList [znPolyToGen (r, v, u), znPolyToGen (r, v, vv), znPolyToGen (r, v, g)])
                   end
               | NONE =>
                   let
                     val _ =
                       case (a, b) of
                           (PariGen.GPol (va, csa), PariGen.GPol (vb, csb)) =>
                             if va <> vb andalso Vector.length csa > 1 andalso Vector.length csb > 1 then
                               argErr ("gcdext", "incompatible polynomial variables")
                             else ()
                         | _ => ()
                     val (va, pa) = genToRatPoly "gcdext" a
                     val (vb, pb) = genToRatPoly "gcdext" b
                     val v = case a of PariGen.GPol _ => va | _ => vb
                     val {g, u, v = vv} = RatPoly.gcdExt (pa, pb)
                   in
                     PariGen.GVec (Vector.fromList [ratPolyToGen (v, u), ratPolyToGen (v, vv), ratPolyToGen (v, g)])
                   end)
    end

  fun bezout (c : PariGen.ctx) (xs : args) : PariGen.gen = gcdext c xs

  fun halfgcd (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b) = expect2 "halfgcd" xs
    in
      case (a, b) of
          (PariGen.GInt x, PariGen.GInt y) =>
            let
              val {m00, m01, m10, m11, a = a1, b = b1} = FactorInt.halfGcd (x, y)
              val mat = PariGen.GMat (Vector.fromList [Vector.fromList [PariGen.GInt m00, PariGen.GInt m01],
                                                       Vector.fromList [PariGen.GInt m10, PariGen.GInt m11]])
            in
              PariGen.GVec (Vector.fromList [mat, PariGen.GCol (Vector.fromList [PariGen.GInt a1, PariGen.GInt b1])])
            end
        | _ =>
            let
              val (va, pa) = genToRatPoly "halfgcd" a
              val (_, pb) = genToRatPoly "halfgcd" b
              val {m00, m01, m10, m11, a = a1, b = b1} = RatPoly.halfGcd (pa, pb)
              val mat = PariGen.GMat (Vector.fromList [Vector.fromList [ratPolyToGen (va, m00), ratPolyToGen (va, m01)],
                                                       Vector.fromList [ratPolyToGen (va, m10), ratPolyToGen (va, m11)]])
            in
              PariGen.GVec (Vector.fromList [mat, PariGen.GCol (Vector.fromList [ratPolyToGen (va, a1), ratPolyToGen (va, b1)])])
            end
    end

  fun lcm (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GMat m] =>
          Vector.foldl (fn (row, acc) =>
            Vector.foldl (fn (x, a) => lcm c [a, x]) acc row) (PariGen.GInt (IntInf.fromInt 1)) m
      | [gv] =>
          List.foldl (fn (x, acc) => lcm c [acc, x]) (PariGen.GInt (IntInf.fromInt 1)) (asVecList "lcm" gv)
      | [a, b] =>
          if isZeroGen a orelse isZeroGen b then PariGen.GInt (IntInf.fromInt 0)
          else
            (case (a, b) of
                 (PariGen.GInt x, PariGen.GInt y) => PariGen.GInt (FactorInt.lcm (x, y))
               | (PariGen.GFrac _, PariGen.GInt _) =>
                   let val prod = Rational.abs (Rational.* (asRat "lcm" a, asRat "lcm" b))
                       val g = asRat "lcm" (gcd c [a, b])
                   in ratToGen (Rational./ (prod, g)) end
               | (PariGen.GInt _, PariGen.GFrac _) =>
                   let val prod = Rational.abs (Rational.* (asRat "lcm" a, asRat "lcm" b))
                       val g = asRat "lcm" (gcd c [a, b])
                   in ratToGen (Rational./ (prod, g)) end
               | (PariGen.GFrac _, PariGen.GFrac _) =>
                   let val prod = Rational.abs (Rational.* (asRat "lcm" a, asRat "lcm" b))
                       val g = asRat "lcm" (gcd c [a, b])
                   in ratToGen (Rational./ (prod, g)) end
               | (PariGen.GInt _, PariGen.GPol _) =>
                   let val g = gcd c [a, b]
                   in gDiv c (gMul c (PariGen.GInt (IntInf.abs (asInt "lcm" a)), b), g) end
               | (PariGen.GPol _, PariGen.GInt _) =>
                   let val g = gcd c [a, b]
                   in gDiv c (gMul c (a, PariGen.GInt (IntInf.abs (asInt "lcm" b))), g) end
               | (PariGen.GFrac _, PariGen.GPol _) =>
                   let val g = gcd c [a, b]
                   in gDiv c (gMul c (ratToGen (Rational.abs (asRat "lcm" a)), b), g) end
               | (PariGen.GPol _, PariGen.GFrac _) =>
                   let val g = gcd c [a, b]
                   in gDiv c (gMul c (a, ratToGen (Rational.abs (asRat "lcm" b))), g) end
               | (PariGen.GPol (va, csa), PariGen.GPol (vb, csb)) =>
                   if va <> vb andalso Vector.length csa > 1 andalso Vector.length csb > 1 then
                     gDiv c (gMul c (a, b), gcd c [a, b])
                   else
                     (case modPolyCtxPair ("lcm", a, b) of
                          SOME (r, fc, v) =>
                            let
                              val (_, pa) = genToZnPoly "lcm" (r, SOME v, a)
                              val (_, pb) = genToZnPoly "lcm" (r, SOME v, b)
                              val g = PolyCtx.gcd fc (pa, pb)
                              val (q, _) = PolyCtx.divRem fc (pa, g)
                            in
                              znPolyToGen (r, v, PolyCtx.mul (Zn.ringCtx r) (q, pb))
                            end
                        | NONE =>
                            let
                              val v = if Vector.length csa > 1 then va else vb
                              val (_, pa) = genToRatPoly "lcm" a
                              val (_, pb) = genToRatPoly "lcm" b
                            in
                              ratPolyToGen (v, RatPoly.lcm (pa, pb))
                            end)
               | _ => argErr ("lcm", "unsupported types"))
      | _ => argErr ("lcm", "expected 1 or 2 arguments")

  fun divrem (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b) = expect2 "divrem" xs
    in
      case (a, b) of
          (PariGen.GInt x, PariGen.GInt y) =>
            let val (q, r) = FactorInt.divRem (x, y)
            in PariGen.GCol (Vector.fromList [PariGen.GInt q, PariGen.GInt r]) end
        | _ =>
            (case modPolyCtxPair ("divrem", a, b) of
                 SOME (r, fc, v) =>
                   let
                     val (_, pa) = genToZnPoly "divrem" (r, SOME v, a)
                     val (_, pb) = genToZnPoly "divrem" (r, SOME v, b)
                     val (q, rem) = PolyCtx.divRem fc (pa, pb)
                   in
                     PariGen.GCol (Vector.fromList [znPolyToGen (r, v, q), znPolyToGen (r, v, rem)])
                   end
               | NONE =>
                   let
                     val _ =
                       case (a, b) of
                           (PariGen.GPol (va, csa), PariGen.GPol (vb, csb)) =>
                             if va <> vb andalso Vector.length csa > 1 andalso Vector.length csb > 1 then
                               argErr ("divrem", "incompatible polynomial variables")
                             else ()
                         | _ => ()
                     val (va, pa) = genToRatPoly "divrem" a
                     val (vb, pb) = genToRatPoly "divrem" b
                     val v = case a of PariGen.GPol _ => va | _ => vb
                     val (q, r) = RatPoly.divRem (pa, pb)
                   in
                     PariGen.GCol (Vector.fromList [ratPolyToGen (v, q), ratPolyToGen (v, r)])
                   end)
    end

  fun chinesePolMod (v1 : string, p1 : PariGen.gen, m1 : PariGen.gen,
                     v2 : string, p2 : PariGen.gen, m2 : PariGen.gen) : PariGen.gen =
    if v1 <> v2 then
      MathError.raiseError (MathError.RingMismatch, "PariPart1.chinese", "polynomial moduli in different variables")
    else
      case modPolyCtxPair ("chinese", m1, m2) of
          SOME (r, fc, v) =>
            let
              val rctx = Zn.ringCtx r
              val (_, rp1) = genToZnPoly "chinese" (r, SOME v, p1)
              val (_, rm1) = genToZnPoly "chinese" (r, SOME v, m1)
              val (_, rp2) = genToZnPoly "chinese" (r, SOME v, p2)
              val (_, rm2) = genToZnPoly "chinese" (r, SOME v, m2)
              val {g, u, ...} = PolyCtx.gcdExt fc (rm1, rm2)
              val diff = PolyCtx.sub rctx (rp2, rp1)
              val (q, rem) = PolyCtx.divRem fc (diff, g)
            in
              if PolyCtx.degree rem >= 0 then
                MathError.raiseError (MathError.Domain, "PariPart1.chinese", "incompatible congruences")
              else
                let
                  val (m1g, _) = PolyCtx.divRem fc (rm1, g)
                  val m = PolyCtx.mul rctx (m1g, rm2)
                  val term = PolyCtx.mul rctx (rm1, PolyCtx.mul rctx (u, q))
                  val (_, res) = PolyCtx.divRem fc (PolyCtx.add rctx (rp1, term), m)
                in
                  PariGen.GPolMod (v, znPolyToGen (r, v, res), znPolyToGen (r, v, m))
                end
            end
        | NONE =>
            let
              val (_, rp1) = genToRatPoly "chinese" p1
              val (_, rm1) = genToRatPoly "chinese" m1
              val (_, rp2) = genToRatPoly "chinese" p2
              val (_, rm2) = genToRatPoly "chinese" m2
              val {g, u, ...} = RatPoly.gcdExt (rm1, rm2)
              val diff = RatPoly.sub (rp2, rp1)
              val (q, rem) = RatPoly.divRem (diff, g)
            in
              if not (RatPoly.isZero rem) then
                MathError.raiseError (MathError.Domain, "PariPart1.chinese", "incompatible congruences")
              else
                let
                  val (m1g, _) = RatPoly.divRem (rm1, g)
                  val m = RatPoly.mul (m1g, rm2)
                  val term = RatPoly.mul (rm1, RatPoly.mul (u, q))
                  val (_, res) = RatPoly.divRem (RatPoly.add (rp1, term), m)
                in
                  PariGen.GPolMod (v1, ratPolyToGen (v1, res), ratPolyToGen (v1, m))
                end
            end

  fun chinese (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      fun combine (a, b) =
        case (a, b) of
            (PariGen.GIntMod (r1, e1), PariGen.GIntMod (r2, e2)) =>
              (case Zn.chinese ((r1, e1), (r2, e2)) of
                   SOME (r, e) => PariGen.GIntMod (r, e)
                 | NONE => MathError.raiseError (MathError.Domain, "PariPart1.chinese", "incompatible congruences"))
          | (PariGen.GPolMod (v1, p1, m1), PariGen.GPolMod (v2, p2, m2)) =>
              chinesePolMod (v1, p1, m1, v2, p2, m2)
          | _ => argErr ("chinese", "expected t_INTMOD or t_POLMOD")
    in
      case xs of
          [a] =>
            (case asVecList "chinese" a of
                 [] => argErr ("chinese", "empty vector")
               | [x] => x
               | h :: t => List.foldl (fn (x, acc) => combine (acc, x)) h t)
        | [a, b] => combine (a, b)
        | _ => argErr ("chinese", "expected 1 or 2 arguments")
    end

  fun cmp (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b) = expect2 "cmp" xs
      val ord = gCmp c (a, b)
    in
      PariGen.GInt (IntInf.fromInt (case ord of LESS => ~1 | EQUAL => 0 | GREATER => 1))
    end

  fun lex (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b) = expect2 "lex" xs
      val ord = gLex c (a, b)
    in
      PariGen.GInt (IntInf.fromInt (case ord of LESS => ~1 | EQUAL => 0 | GREATER => 1))
    end

  fun content (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "content" xs of
        g as PariGen.GPol (_, cs) =>
          if Vector.length cs = 0 then PariGen.GInt (IntInf.fromInt 0)
          else if isIntPolyGen g then PariGen.GInt (IntPoly.content (#2 (genToIntPoly "content" g)))
          else if isRatPolyGen g then
            let val (p, d) = RatPoly.clearDenom (#2 (genToRatPoly "content" g))
            in ratToGen (Rational.make (IntPoly.content p, d)) end
          else Vector.foldl (fn (x, acc) => gcd c [acc, x]) (PariGen.GInt (IntInf.fromInt 0)) cs
      | PariGen.GInt n => PariGen.GInt (IntInf.abs n)
      | PariGen.GFrac q => ratToGen (Rational.abs q)
      | PariGen.GVec v =>
          Vector.foldl (fn (x, acc) => gcd c [acc, x]) (PariGen.GInt (IntInf.fromInt 0)) v
      | PariGen.GCol v =>
          Vector.foldl (fn (x, acc) => gcd c [acc, x]) (PariGen.GInt (IntInf.fromInt 0)) v
      | PariGen.GVecSmall v =>
          Vector.foldl (fn (x, acc) => gcd c [acc, PariGen.GInt (IntInf.fromInt x)]) (PariGen.GInt (IntInf.fromInt 0)) v
      | PariGen.GMat m =>
          Vector.foldl (fn (row, acc) =>
            Vector.foldl (fn (x, a) => gcd c [a, x]) acc row) (PariGen.GInt (IntInf.fromInt 0)) m
      | _ => argErr ("content", "unsupported type")

  fun contfrac (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, nmaxOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gn] =>
              let val k = asSmallInt "contfrac" gn
              in
                if k < 0 then MathError.raiseError (MathError.Domain, "PariPart1.contfrac", "nmax must be >= 0")
                else (a, SOME k)
              end
          | _ => argErr ("contfrac", "expected 1 or 2 arguments")
      val qs =
        case gx of
            PariGen.GInt n => [n]
          | PariGen.GFrac r => ArithFn.contFracRat r
          | PariGen.GReal b =>
              (case nmaxOpt of
                   SOME 0 => []
                 | SOME k => BallAnalysis.contFracBall (b, k)
                 | NONE => BallAnalysis.contFracBall (b, 32))
          | _ => argErr ("contfrac", "expected t_INT, t_FRAC, or t_REAL")
      val qs2 = case nmaxOpt of SOME k => if List.length qs > k then List.take (qs, k) else qs | NONE => qs
    in
      PariGen.GVec (Vector.fromList (List.map PariGen.GInt qs2))
    end

  fun contfracpnqn (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, n) =
        case xs of
            [a] => (a, ~1)
          | [a, gn] => (a, asSmallInt "contfracpnqn" gn)
          | _ => argErr ("contfracpnqn", "expected (v) or (v, n)")
      val terms = List.map (asInt "contfracpnqn") (asVecList "contfracpnqn" gx)
      val pqs = ArithFn.contFracPnqn (terms, true)
    in
      if n < 0 then
        let
          val ((pm, qm), (pm1, qm1)) =
            case List.rev pqs of
                [] => ((IntInf.fromInt 1, IntInf.fromInt 0), (IntInf.fromInt 0, IntInf.fromInt 1))
              | [(p0, q0)] => ((p0, q0), (IntInf.fromInt 1, IntInf.fromInt 0))
              | (a0 :: a1 :: _) => (a0, a1)
        in
          PariGen.GMat (Vector.fromList [
            Vector.fromList [PariGen.GInt pm, PariGen.GInt pm1],
            Vector.fromList [PariGen.GInt qm, PariGen.GInt qm1]])
        end
      else
        let
          val len = List.length pqs
          val k = if n >= len then len else n + 1
        in
          if k <= 0 then PariGen.GMat (Vector.fromList [])
          else
            let
              val sel = List.take (pqs, k)
              val row0 = Vector.fromList (List.map (fn (p, _) => PariGen.GInt p) sel)
              val row1 = Vector.fromList (List.map (fn (_, q) => PariGen.GInt q) sel)
            in
              PariGen.GMat (Vector.fromList [row0, row1])
            end
        end
    end

  fun max (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "max" xs
    in if gCmp c (a, b) = LESS then b else a end

  fun min (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "min" xs
    in if gCmp c (a, b) = GREATER then b else a end

  fun vecOrMatElements (oper : string) (g : PariGen.gen) : PariGen.gen list =
    case g of
        PariGen.GMat m =>
          List.rev (Vector.foldl (fn (row, acc) =>
            Vector.foldl (fn (x, a) => x :: a) acc row) [] m)
      | _ => asVecList oper g

  fun vecmax (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val elems = vecOrMatElements "vecmax" (expect1 "vecmax" xs)
    in
      case elems of
          [] => argErr ("vecmax", "empty vector")
        | h :: t => List.foldl (fn (x, best) => if gCmp c (x, best) = GREATER then x else best) h t
    end

  fun vecmin (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val elems = vecOrMatElements "vecmin" (expect1 "vecmin" xs)
    in
      case elems of
          [] => argErr ("vecmin", "empty vector")
        | h :: t => List.foldl (fn (x, best) => if gCmp c (x, best) = LESS then x else best) h t
    end

  fun checkBudgetCount (b : MathBudget.t, oper : string, n : int) : unit =
    if n < 0 then
      MathError.raiseError (MathError.Domain, oper, "count must be >= 0")
    else if n > #maxIters b then
      MathError.raiseError (MathError.Budget, oper, "count exceeds budget")
    else ()

  fun mulByPow2 (c : PariGen.ctx, oper : string) (gx : PariGen.gen, n : int) : PariGen.gen =
    let
      val negN = IntInf.~ (IntInf.fromInt n)
      val maxB = #maxBits (#budget c)
      fun checkShiftBits (baseBits : int, shiftAmt : int) =
        if shiftAmt > maxB orelse baseBits > maxB - shiftAmt then
          MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "result bit length exceeds budget")
        else if baseBits + shiftAmt > 0 then
          MathBudget.checkBits (#budget c, "PariPart1." ^ oper, baseBits + shiftAmt)
        else ()
    in
      case gx of
          PariGen.GInt x =>
            if x = IntInf.fromInt 0 orelse n = 0 then gx
            else if n > 0 then
              (checkShiftBits (MathBits.bitLength x, n);
               PariGen.GInt (MathBits.shift (x, n)))
            else
              let
                val k = IntInf.toInt negN handle Overflow =>
                  MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "shift exponent too large")
                val _ = checkShiftBits (0, k)
              in
                ratToGen (Rational.make (x, IntInf.<< (IntInf.fromInt 1, Word.fromInt k)))
              end
        | PariGen.GFrac q =>
            if Rational.isZero q orelse n = 0 then gx
            else if n > 0 then
              (checkShiftBits (MathBits.bitLength (Rational.num q), n);
               ratToGen (Rational.* (q, Rational.fromIntInf (IntInf.<< (IntInf.fromInt 1, Word.fromInt n)))))
            else
              let
                val k = IntInf.toInt negN handle Overflow =>
                  MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "shift exponent too large")
                val _ = checkShiftBits (MathBits.bitLength (Rational.den q), k)
              in
                ratToGen (Rational./ (q, Rational.fromIntInf (IntInf.<< (IntInf.fromInt 1, Word.fromInt k))))
              end
        | PariGen.GReal x => PariGen.GReal (RealBall.mul2Exp (x, IntInf.fromInt n))
        | PariGen.GComplex z => cballToGen (ComplexBall.mul2Exp (z, IntInf.fromInt n))
        | PariGen.GPol (v, cs) => trimPol (v, Vector.map (fn co => mulByPow2 (c, oper) (co, n)) cs)
        | PariGen.GSer (v, valn, cs) =>
            let val (v2, cs2) = normalizeSerCoeffs (valn, Vector.map (fn co => mulByPow2 (c, oper) (co, n)) cs)
            in PariGen.GSer (v, v2, cs2) end
        | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => mulByPow2 (c, oper) (x, n)) v)
        | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => mulByPow2 (c, oper) (x, n)) v)
        | PariGen.GMat m => PariGen.GMat (Vector.map (fn row => Vector.map (fn x => mulByPow2 (c, oper) (x, n)) row) m)
        | _ => argErr (oper, "unsupported type")
    end

  fun shift (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn) = expect2 "shift" xs
      val nInf = asInt "shift" gn
      val n = asSmallInt "shift" gn
    in
      case gx of
          PariGen.GInt x =>
            if x = IntInf.fromInt 0 orelse n = 0 then gx
            else if n > 0 then
              let
                val bl = MathBits.bitLength x
                val maxB = #maxBits (#budget c)
              in
                if n > maxB orelse bl > maxB - n then
                  MathError.raiseError (MathError.Budget, "PariPart1.shift", "shifted integer exceeds bit budget")
                else
                  PariGen.GInt (MathBits.shift (x, n))
              end
            else
              let val bl = IntInf.fromInt (MathBits.bitLength x)
              in
                if IntInf.<= (nInf, IntInf.~ bl) then PariGen.GInt (IntInf.fromInt 0)
                else PariGen.GInt (MathBits.shift (x, n))
              end
        | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => shift c [x, gn]) v)
        | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => shift c [x, gn]) v)
        | PariGen.GMat m => PariGen.GMat (Vector.map (fn row => Vector.map (fn x => shift c [x, gn]) row) m)
        | _ => mulByPow2 (c, "shift") (gx, n)
    end

  fun shiftmul (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn) = expect2 "shiftmul" xs
      val n = asSmallInt "shiftmul" gn
    in
      mulByPow2 (c, "shiftmul") (gx, n)
    end

  fun sign (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val s =
        case expect1 "sign" xs of
            PariGen.GInt n => IntInf.sign n
          | PariGen.GFrac q => Rational.sign q
          | PariGen.GReal x =>
              if RealBall.isZero x then 0
              else if RealBall.isPositive x then 1
              else if RealBall.isNegative x then ~1
              else BigFloat.sign (RealBall.mid x)
          | PariGen.GInf sgn => if sgn >= 0 then 1 else ~1
          | g => argErr ("sign", "cannot compute sign of " ^ PariGen.typeName g)
    in
      PariGen.GInt (IntInf.fromInt s)
    end

  (* ---- Number theoretical (67 functions) ---- *)

  fun addprimes (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GVec (Vector.fromList (List.map PariGen.GInt (#extraPrimes c)))
      | [PariGen.GInt p] =>
          PariGen.GVec (Vector.fromList (List.map PariGen.GInt ((#extraPrimes c) @ [p])))
      | [gv] =>
          let val ps = List.map (asInt "addprimes") (asVecList "addprimes" gv)
          in PariGen.GVec (Vector.fromList (List.map PariGen.GInt ((#extraPrimes c) @ ps))) end
      | _ => argErr ("addprimes", "expected 0 or 1 arguments")

  fun removeprimes (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [] => PariGen.GVec (Vector.fromList (List.map PariGen.GInt (#extraPrimes c)))
      | [gv] =>
          let
            val rem = case gv of PariGen.GInt p => [p] | _ => List.map (asInt "removeprimes") (asVecList "removeprimes" gv)
            val kept = List.filter (fn p => not (List.exists (fn q => p = q) rem)) (#extraPrimes c)
          in
            PariGen.GVec (Vector.fromList (List.map PariGen.GInt kept))
          end
      | _ => argErr ("removeprimes", "expected 0 or 1 arguments")

  fun bigomega (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntInf.fromInt (ArithFn.bigOmega (asInt "bigomega" (expect1 "bigomega" xs))))

  fun omega (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntInf.fromInt (ArithFn.omega (asInt "omega" (expect1 "omega" xs))))

  fun core (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gn] => PariGen.GInt (#1 (ArithFn.core (asInt "core" gn)))
      | [gn, gf] =>
          let
            val (c0, f0) = ArithFn.core (asInt "core" gn)
          in
            if asBoolFlag "core" gf then PariGen.GVec (Vector.fromList [PariGen.GInt c0, PariGen.GInt f0])
            else PariGen.GInt c0
          end
      | _ => argErr ("core", "expected (n) or (n, flag)")

  fun coredisc (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gn] => PariGen.GInt (#1 (ArithFn.coreDisc (asInt "coredisc" gn)))
      | [gn, gf] =>
          let
            val (d0, f0) = ArithFn.coreDisc (asInt "coredisc" gn)
          in
            if asBoolFlag "coredisc" gf then PariGen.GVec (Vector.fromList [PariGen.GInt d0, PariGen.GInt f0])
            else PariGen.GInt d0
          end
      | _ => argErr ("coredisc", "expected (n) or (n, flag)")

  fun eulerphi (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (ArithFn.eulerPhi (asInt "eulerphi" (expect1 "eulerphi" xs)))

  fun istotient (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, nOpt) =
        case xs of
            [a] => (a, false)
          | [a, _] => (a, true)
          | _ => argErr ("istotient", "expected (n) or (n, &k)")
    in
      case ArithFn.isTotient (asInt "istotient" gn) of
          SOME k => if nOpt then PariGen.GVec (Vector.fromList [PariGen.GInt (IntInf.fromInt 1), PariGen.GInt k])
                    else PariGen.GInt (IntInf.fromInt 1)
        | NONE => PariGen.GInt (IntInf.fromInt 0)
    end

  fun moebius (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntInf.fromInt (ArithFn.moebius (asInt "moebius" (expect1 "moebius" xs))))

  fun numdiv (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (ArithFn.numDiv (asInt "numdiv" (expect1 "numdiv" xs)))

  fun sigma (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gn] => PariGen.GInt (ArithFn.sigma (asInt "sigma" gn, 1))
      | [gn, gk] => PariGen.GInt (ArithFn.sigma (asInt "sigma" gn, asSmallInt "sigma" gk))
      | _ => argErr ("sigma", "expected (n) or (n, k)")

  fun isfundamental (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    boolToGen (ArithFn.isFundamental (asInt "isfundamental" (expect1 "isfundamental" xs)))

  fun ispowerful (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    boolToGen (ArithFn.isPowerful (asInt "ispowerful" (expect1 "ispowerful" xs)))

  fun issquarefree (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    boolToGen (ArithFn.isSquareFree (asInt "issquarefree" (expect1 "issquarefree" xs)))

  fun hilbert (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, b, pOpt) =
        case xs of
            [ga, gb] => (asRat "hilbert" ga, asRat "hilbert" gb, NONE)
          | [ga, gb, gp] =>
              let val pv = asInt "hilbert" gp
              in (asRat "hilbert" ga, asRat "hilbert" gb,
                  if pv = IntInf.fromInt 0 then NONE else SOME pv)
              end
          | _ => argErr ("hilbert", "expected (x, y) or (x, y, p)")
    in
      PariGen.GInt (IntInf.fromInt (ArithFn.hilbert (a, b, pOpt)))
    end

  fun sumdedekind (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (h, k) = expect2 "sumdedekind" xs
    in ratToGen (ArithFn.sumDedekind (asInt "sumdedekind" h, asInt "sumdedekind" k)) end

  fun ramanujantau (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (ArithFn.ramanujanTau (asInt "ramanujantau" (expect1 "ramanujantau" xs)))

  fun dirmul (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "dirmul" xs
      val a = asVec "dirmul" ga
      val b = asVec "dirmul" gb
    in
      PariGen.GVec (ArithFn.dirMul (genRingCtx c) (a, b))
    end

  fun dirdiv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "dirdiv" xs
      val a = asVec "dirdiv" ga
      val b = asVec "dirdiv" gb
    in
      PariGen.GVec (ArithFn.dirDiv (genRingCtx c) (a, b))
    end

  fun direuler (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, glim) =
        case xs of
            [f, lim] => (asClosure "direuler" f, asSmallInt "direuler" lim)
          | [f, _, lim] => (asClosure "direuler" f, asSmallInt "direuler" lim)
          | _ => argErr ("direuler", "expected (f, lim)")
      fun localFactor (p : IntInf.int) : PariGen.gen vector =
        let
          val res = gf (c, [PariGen.GInt p])
        in
          case res of
              PariGen.GPol (_, cs) => cs
            | PariGen.GVec v => v
            | _ => Vector.fromList [res]
        end
    in
      PariGen.GVec (ArithFn.dirEuler (genRingCtx c) (localFactor, glim))
    end

  fun dirpowers (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gs) = expect2 "dirpowers" xs
      val n = asSmallInt "dirpowers" gn
      val s = PariGen.toComplexBall (c, gs)
    in
      PariGen.GVec (Vector.map cballToGen (ArithFn.dirPowers (#bitPrec c) (n, s)))
    end

  fun dirpowerssum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, s, fOpt) =
        case xs of
            [gn, gs] => (asSmallInt "dirpowerssum" gn, PariGen.toComplexBall (c, gs), NONE)
          | [gn, gs, gf] =>
              let val f = asClosure "dirpowerssum" gf
              in (asSmallInt "dirpowerssum" gn, PariGen.toComplexBall (c, gs),
                  SOME (fn k => PariGen.toComplexBall (c, f (c, [PariGen.GInt k]))))
              end
          | _ => argErr ("dirpowerssum", "expected (n, s) or (n, s, f)")
    in
      cballToGen (ArithFn.dirPowersSum (#bitPrec c) (n, s, fOpt))
    end

  fun factorial (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (Comb.factorial (asSmallInt "factorial" (expect1 "factorial" xs)))

  fun factorOptsFromCtx (c : PariGen.ctx) (limOpt : IntInf.int option) : FactorInt.opts = {
    prove = #factorProven c,
    trialLimit = limOpt,
    extraPrimes = #extraPrimes c,
    budget = #budget c
  }

  fun factorIntToMat (c : PariGen.ctx) (n : IntInf.int, limOpt : IntInf.int option) : PariGen.gen =
    let
      val fac = FactorInt.factor (factorOptsFromCtx c limOpt) n
      val rows0 = List.map (fn (p, e) => Vector.fromList [PariGen.GInt p, PariGen.GInt (IntInf.fromInt e)]) (#factors fac)
      val rows =
        if #sign fac < 0 then
          Vector.fromList [PariGen.GInt (IntInf.fromInt ~1), PariGen.GInt (IntInf.fromInt 1)] :: rows0
        else if #sign fac = 0 then
          [Vector.fromList [PariGen.GInt (IntInf.fromInt 0), PariGen.GInt (IntInf.fromInt 1)]]
        else rows0
    in
      PariGen.GMat (Vector.fromList rows)
    end

  fun factorint (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gn] => factorIntToMat c (asInt "factorint" gn, NONE)
      | [gn, gf] =>
          let
            val fl = asSmallInt "factorint" gf
          in
            if fl < 0 then MathError.raiseError (MathError.Domain, "PariPart1.factorint", "flag must be >= 0")
            else factorIntToMat c (asInt "factorint" gn, NONE)
          end
      | _ => argErr ("factorint", "expected (n) or (n, flag)")

  fun divisors (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gn] => PariGen.GVec (Vector.map PariGen.GInt (FactorInt.divisors (asInt "divisors" gn)))
      | [gn, gf] =>
          if asBoolFlag "divisors" gf then
            let
              val ds = FactorInt.divisorsFactored (asInt "divisors" gn)
              fun facMat fac =
                PariGen.GMat (Vector.fromList
                  (List.map (fn (p, e) => Vector.fromList [PariGen.GInt p, PariGen.GInt (IntInf.fromInt e)]) (#factors fac)))
            in
              PariGen.GVec (Vector.map (fn (d, fac) =>
                PariGen.GVec (Vector.fromList [PariGen.GInt d, facMat fac])) ds)
            end
          else PariGen.GVec (Vector.map PariGen.GInt (FactorInt.divisors (asInt "divisors" gn)))
      | _ => argErr ("divisors", "expected (n) or (n, flag)")

  fun divisorslenstra (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gr, gs) = expect3 "divisorslenstra" xs
      val ds = FactorInt.divisorsLenstra (asInt "divisorslenstra" gn, asInt "divisorslenstra" gr, asInt "divisorslenstra" gs)
    in
      PariGen.GVec (Vector.fromList (List.map PariGen.GInt ds))
    end

  fun factorback (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GMat m] =>
          let
            fun step (row, acc) =
              if Vector.length row <> 2 then argErr ("factorback", "expected 2-column factorization matrix")
              else
                let
                  val base = Vector.sub (row, 0)
                  val e = asInt "factorback" (Vector.sub (row, 1))
                in
                  gMul c (acc, gPow c "factorback" (base, e))
                end
          in
            Vector.foldl step (PariGen.GInt (IntInf.fromInt 1)) m
          end
      | [gv, ge] =>
          let
            val vs = asVec "factorback" gv
            val es = asVec "factorback" ge
          in
            if Vector.length vs <> Vector.length es then argErr ("factorback", "vector length mismatch")
            else
              let
                fun loop i acc =
                  if i >= Vector.length vs then acc
                  else loop (i + 1) (gMul c (acc, gPow c "factorback" (Vector.sub (vs, i), asInt "factorback" (Vector.sub (es, i)))))
              in
                loop 0 (PariGen.GInt (IntInf.fromInt 1))
              end
          end
      | [PariGen.GVec v] => factorback c [PariGen.GVec v, PariGen.GVec (Vector.tabulate (Vector.length v, fn _ => PariGen.GInt (IntInf.fromInt 1)))]
      | _ => argErr ("factorback", "expected (fa) or (fa, e)")

  fun makeFpFiniteFieldCtx (oper : string, p : IntInf.int) : Zn.ring * Zn.elem RingCtx.finite_field_ctx =
    let
      val r = Zn.make p
      val fctx =
        case Zn.fieldCtxOpt r of
            SOME fc => fc
          | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1." ^ oper, "p must be prime")
      val ffCtx : Zn.elem RingCtx.finite_field_ctx = {
        field = fctx,
        prime = p,
        degree = 1,
        order = p,
        primRoot = Zn.ofInt (r, Option.getOpt (ZnStar.primRoot p, IntInf.fromInt 1)),
        frobenius = fn (x, _) => x
      }
    in
      (r, ffCtx)
    end

  fun factorModPoly (p : IntInf.int, v : string, ip : IntPoly.t, degOnly : bool) : PariGen.gen =
    let
      val r = Zn.make p
      val _ =
        case Zn.fieldCtxOpt r of
            SOME _ => ()
          | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1.factormod", "p must be prime")
      val (_, facs) = PolyCtx.factorModPrime (p, ip)
      fun modPol poly =
        PariGen.GPol (v, Vector.map (fn c0 => PariGen.GIntMod (r, Zn.ofInt (r, c0))) (IntPoly.toCoeffs poly))
      val rows =
        if degOnly then
          List.map (fn (f, e) => Vector.fromList [PariGen.GInt (IntInf.fromInt (IntPoly.degree f)),
                                                  PariGen.GInt (IntInf.fromInt e)]) facs
        else
          List.map (fn (f, e) => Vector.fromList [modPol f, PariGen.GInt (IntInf.fromInt e)]) facs
    in
      PariGen.GMat (Vector.fromList rows)
    end

  fun factorff (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gfOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, b] => (a, SOME b)
          | _ => argErr ("factorff", "expected (T) or (T, a)")
    in
      case gp of
          PariGen.GPol (v, cs) =>
            let
              fun findField i =
                if i >= Vector.length cs then NONE
                else case Vector.sub (cs, i) of
                         PariGen.GFfElt (f, _) => SOME f
                       | _ => findField (i + 1)
              val f =
                case (gfOpt, findField 0) of
                    (SOME (PariGen.GFfElt (f0, _)), _) => f0
                  | (_, SOME f0) => f0
                  | _ => argErr ("factorff", "expected polynomial over t_FFELT")
              fun toElt (PariGen.GFfElt (f2, e)) =
                    if sameFiniteField (f, f2) then e
                    else MathError.raiseError (MathError.RingMismatch, "PariPart1.factorff", "incompatible finite field coefficients")
                | toElt (PariGen.GInt n) = FiniteField.ofInt (f, n)
                | toElt (PariGen.GIntMod (_, e)) = FiniteField.ofInt (f, Zn.lift e)
                | toElt _ = argErr ("factorff", "invalid polynomial coefficient")
              val ffCtx = FiniteField.finiteFieldCtx f
              val poly = Vector.map toElt cs
              val (_, facs) = PolyCtx.factorFiniteField ffCtx poly
              val rows = List.map (fn (fac, e) =>
                Vector.fromList [PariGen.GPol (v, Vector.map (fn el => PariGen.GFfElt (f, el)) fac),
                                 PariGen.GInt (IntInf.fromInt e)]) facs
            in
              PariGen.GMat (Vector.fromList rows)
            end
        | _ => argErr ("factorff", "expected t_POL")
    end

  fun factormod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, p, flag) =
        case xs of
            [gp0 as PariGen.GPol _, gpMod] => (gp0, asInt "factormod" gpMod, 0)
          | [gp0 as PariGen.GPol _, gpMod, gf] => (gp0, asInt "factormod" gpMod, asSmallInt "factormod" gf)
          | [gp0 as PariGen.GPol (_, cs)] =>
              (case findIntModPolyMod cs of
                   SOME pm => (gp0, pm, 0)
                 | NONE => argErr ("factormod", "expected modulus p"))
          | _ => argErr ("factormod", "expected (T, p) or (T, p, flag)")
      val r = Zn.make p
      val (v, zcs) = genToZnPoly "factormod" (r, NONE, gp)
      val ip = IntPoly.fromCoeffs (Vector.map Zn.lift zcs)
    in
      factorModPoly (p, v, ip, flag <> 0)
    end

  fun factormodSQF (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, p) =
        case xs of
            [gp0, gpMod] => (gp0, asInt "factormodSQF" gpMod)
          | [gp0 as PariGen.GPol (_, cs)] =>
              (case findIntModPolyMod cs of
                   SOME pm => (gp0, pm)
                 | NONE => argErr ("factormodSQF", "expected (T, p)"))
          | _ => argErr ("factormodSQF", "expected (T, p)")
      val (r, ffCtx) = makeFpFiniteFieldCtx ("factormodSQF", p)
      val (v, poly) = genToZnPoly "factormodSQF" (r, NONE, gp)
      val facs = PolyCtx.factorSqf ffCtx poly
      val rows = List.map (fn (fac, e) =>
        Vector.fromList [PariGen.GPol (v, Vector.map (fn x => PariGen.GIntMod (r, x)) fac),
                         PariGen.GInt (IntInf.fromInt e)]) facs
    in
      PariGen.GMat (Vector.fromList rows)
    end

  fun factormodDDF (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, p) =
        case xs of
            [gp0, gpMod] => (gp0, asInt "factormodDDF" gpMod)
          | [gp0 as PariGen.GPol (_, cs)] =>
              (case findIntModPolyMod cs of
                   SOME pm => (gp0, pm)
                 | NONE => argErr ("factormodDDF", "expected (T, p)"))
          | _ => argErr ("factormodDDF", "expected (T, p)")
      val (r, ffCtx) = makeFpFiniteFieldCtx ("factormodDDF", p)
      val (v, poly) = genToZnPoly "factormodDDF" (r, NONE, gp)
      val facs = PolyCtx.factorDdf ffCtx poly
      val rows = List.map (fn (fac, d) =>
        Vector.fromList [PariGen.GPol (v, Vector.map (fn x => PariGen.GIntMod (r, x)) fac),
                         PariGen.GInt (IntInf.fromInt d)]) facs
    in
      PariGen.GMat (Vector.fromList rows)
    end

  fun factorcantor (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, p) =
        case xs of
            [gp0, gpMod] => (gp0, asInt "factorcantor" gpMod)
          | [gp0 as PariGen.GPol (_, cs)] =>
              (case findIntModPolyMod cs of
                   SOME pm => (gp0, pm)
                 | NONE => argErr ("factorcantor", "expected (T, p)"))
          | _ => argErr ("factorcantor", "expected (T, p)")
      val (r, ffCtx) = makeFpFiniteFieldCtx ("factorcantor", p)
      val (v, poly) = genToZnPoly "factorcantor" (r, NONE, gp)
      val ddf = PolyCtx.factorDdf ffCtx poly
      val splits = List.concat (List.map (fn (h, d) => PolyCtx.factorCantor ffCtx (h, d)) ddf)
    in
      PariGen.GVec (Vector.fromList (List.map (fn fac =>
        PariGen.GPol (v, Vector.map (fn x => PariGen.GIntMod (r, x)) fac)) splits))
    end

  fun factormodcyclo (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gp) = expect2 "factormodcyclo" xs
      val facs = PolyCtx.factorModCyclo (asSmallInt "factormodcyclo" gn, asInt "factormodcyclo" gp)
    in
      PariGen.GVec (Vector.fromList (List.map (fn ip => intPolyToGen ("x", ip)) facs))
    end

  fun factor (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GInt n] => factorIntToMat c (n, NONE)
      | [PariGen.GInt n, glim] =>
          let val l = asInt "factor" glim
          in factorIntToMat c (n, if l > IntInf.fromInt 0 then SOME l else NONE) end
      | [PariGen.GFrac q] =>
          let
            val fac = FactorInt.factorRational (factorOptsFromCtx c NONE) q
            val rows0 = List.map (fn (p, e) => Vector.fromList [PariGen.GInt p, PariGen.GInt (IntInf.fromInt e)]) (#factors fac)
            val rows = if #sign fac < 0 then
                         Vector.fromList [PariGen.GInt (IntInf.fromInt ~1), PariGen.GInt (IntInf.fromInt 1)] :: rows0
                       else rows0
          in
            PariGen.GMat (Vector.fromList rows)
          end
      | [g as PariGen.GPol (v, cs)] =>
          let
            fun hasFfElt i =
              if i >= Vector.length cs then false
              else case Vector.sub (cs, i) of
                       PariGen.GFfElt _ => true
                     | _ => hasFfElt (i + 1)
          in
            if isZeroGen g then
              PariGen.GMat (Vector.fromList [
                Vector.fromList [PariGen.GPol (v, Vector.fromList []), PariGen.GInt (IntInf.fromInt 1)]])
            else if hasFfElt 0 then factorff c [g]
            else case findIntModPolyMod cs of
                     SOME p => factormod c [g, PariGen.GInt p]
                   | NONE =>
                       if isIntPolyGen g then
                         let
                           val (_, facs) = PolyFactor.factorIntPoly (#2 (genToIntPoly "factor" g))
                           val pRows = List.map (fn (ip, e) => Vector.fromList [intPolyToGen (v, ip), PariGen.GInt (IntInf.fromInt e)]) facs
                         in
                           PariGen.GMat (Vector.fromList pRows)
                         end
                       else if isRatPolyGen g then
                         let
                           val (ip, _) = RatPoly.clearDenom (#2 (genToRatPoly "factor" g))
                           val (_, facs) = PolyFactor.factorIntPoly ip
                           val pRows = List.map (fn (fp, e) => Vector.fromList [intPolyToGen (v, fp), PariGen.GInt (IntInf.fromInt e)]) facs
                         in
                           PariGen.GMat (Vector.fromList pRows)
                         end
                       else argErr ("factor", "unsupported polynomial coefficients")
          end
      | _ => argErr ("factor", "expected (x) or (x, lim)")

  fun ffgen (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GInt p] =>
          let val f = FiniteField.initSparse (p, 1) in PariGen.GFfElt (f, FiniteField.gen f) end
      | [PariGen.GInt p, gn as PariGen.GInt _] =>
          let val f = FiniteField.initSparse (p, asSmallInt "ffgen" gn) in PariGen.GFfElt (f, FiniteField.gen f) end
      | [PariGen.GPol (_, cs)] =>
          let
            fun extract (PariGen.GIntMod (r, e)) = (SOME (Zn.modulus r), Zn.lift e)
              | extract (PariGen.GInt k) = (NONE, k)
              | extract _ = argErr ("ffgen", "expected integer or t_INTMOD polynomial coefficients")
            val pairs = Vector.map extract cs
            val pOpt = Vector.foldl (fn ((po, _), acc) => case acc of SOME _ => acc | NONE => po) NONE pairs
            val p = case pOpt of SOME pv => pv | NONE => argErr ("ffgen", "expected prime modulus in polynomial")
            val f = FiniteField.fromPoly (p, Vector.map #2 pairs)
          in
            PariGen.GFfElt (f, FiniteField.gen f)
          end
      | _ => argErr ("ffgen", "expected (p), (p, n), or (T)")

  fun ffinit (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gn, v) =
        case xs of
            [a, b] => (a, b, "x")
          | [a, b, PariGen.GStr vn] => (a, b, vn)
          | [a, b, PariGen.GPol (vn, _)] => (a, b, vn)
          | _ => argErr ("ffinit", "expected (p, n) or (p, n, var)")
      val p = asInt "ffinit" gp
      val n = asSmallInt "ffinit" gn
      val f = FiniteField.initSparse (p, n)
      val r = Zn.make p
    in
      PariGen.GPol (v, Vector.map (fn c0 => PariGen.GIntMod (r, Zn.ofInt (r, c0))) (FiniteField.modulusPoly f))
    end

  fun ffnbirred (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (p, n, fl) =
        case xs of
            [gp, gn] => (asInt "ffnbirred" gp, asSmallInt "ffnbirred" gn, 0)
          | [gp, gn, gfl] => (asInt "ffnbirred" gp, asSmallInt "ffnbirred" gn, asSmallInt "ffnbirred" gfl)
          | _ => argErr ("ffnbirred", "expected (q, n) or (q, n, fl)")
    in
      if fl = 0 then PariGen.GInt (FiniteField.nbIrred (p, n))
      else if fl = 1 then
        if n <= 0 then PariGen.GInt (IntInf.fromInt 0)
        else
          let
            val _ = checkBudgetCount (#budget c, "PariPart1.ffnbirred", n)
            fun sumK k acc =
              if k > n then acc
              else sumK (k + 1) (IntInf.+ (acc, FiniteField.nbIrred (p, k)))
          in
            PariGen.GInt (sumK 1 (IntInf.fromInt 0))
          end
      else MathError.raiseError (MathError.Domain, "PariPart1.ffnbirred", "fl must be 0 or 1")
    end

  fun fffrobenius (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, k) =
        case xs of
            [a] => (a, 1)
          | [a, gk] => (a, asSmallInt "fffrobenius" gk)
          | _ => argErr ("fffrobenius", "expected (x) or (x, k)")
    in
      case gx of
          PariGen.GFfElt (f, e) => PariGen.GFfElt (f, FiniteField.frobenius (f, e, k))
        | _ => argErr ("fffrobenius", "expected t_FFELT")
    end

  fun fforder (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, oOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, _] => (a, NONE)
          | _ => argErr ("fforder", "expected (x) or (x, o)")
    in
      case gx of
          PariGen.GFfElt (f, e) => PariGen.GInt (FiniteField.elemOrder (f, e, oOpt))
        | _ => argErr ("fforder", "expected t_FFELT")
    end

  fun ffprimroot (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "ffprimroot" xs of
        PariGen.GFfElt (f, _) => PariGen.GFfElt (f, #gen (FiniteField.primRoot f))
      | _ => argErr ("ffprimroot", "expected t_FFELT")

  fun fflog (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gg) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | _ => argErr ("fflog", "expected (x, g) or (x, g, o)")
    in
      case (gx, gg) of
          (PariGen.GFfElt (f1, e1), PariGen.GFfElt (f2, e2)) =>
            if not (sameFiniteField (f1, f2)) then
              MathError.raiseError (MathError.RingMismatch, "PariPart1.fflog", "elements belong to different finite fields")
            else
              (case FiniteField.dlog (f1, e1, e2, NONE) of
                   SOME k => PariGen.GInt k
                 | NONE => PariGen.GVec (Vector.fromList []))
        | _ => argErr ("fflog", "expected t_FFELT arguments")
    end

  fun ffembed (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "ffembed" xs
    in
      case (ga, gb) of
          (PariGen.GFfElt (fa, _), PariGen.GFfElt (fb, _)) =>
            let
              val m = FiniteField.embed (fa, fb)
              val img = FiniteField.applyMap (m, FiniteField.gen fa)
            in
              PariGen.GVec (Vector.fromList [PariGen.GFfElt (fa, FiniteField.gen fa),
                                              PariGen.GFfElt (fb, img)])
            end
        | _ => argErr ("ffembed", "expected two t_FFELT values")
    end

  fun ffextend (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gp) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | _ => argErr ("ffextend", "expected (a, P)")
      val (fa, _) = case ga of PariGen.GFfElt p => p | _ => argErr ("ffextend", "expected t_FFELT")
      val relCs =
        case gp of
            PariGen.GPol (_, cs) =>
              Vector.map (fn PariGen.GFfElt (f2, e) =>
                               if sameFiniteField (fa, f2) then e
                               else MathError.raiseError (MathError.RingMismatch, "PariPart1.ffextend", "incompatible finite field coefficient")
                           | PariGen.GInt n => FiniteField.ofInt (fa, n)
                           | PariGen.GIntMod (_, e) => FiniteField.ofInt (fa, Zn.lift e)
                           | _ => argErr ("ffextend", "invalid polynomial coefficient")) cs
          | _ => argErr ("ffextend", "expected t_POL")
      val (fb, m) = FiniteField.extend (fa, relCs)
      val img = FiniteField.applyMap (m, FiniteField.gen fa)
      val mapVec = PariGen.GVec (Vector.fromList [PariGen.GFfElt (fa, FiniteField.gen fa),
                                                  PariGen.GFfElt (fb, img)])
    in
      PariGen.GVec (Vector.fromList [PariGen.GFfElt (fb, FiniteField.gen fb), mapVec])
    end

  fun evalFfMap (f : FiniteField.field, img : FiniteField.elt, srcF : FiniteField.field, x : FiniteField.elt) : FiniteField.elt =
    let
      val cs = FiniteField.toCoeffs (srcF, x)
      val n = Vector.length cs
      fun horner i acc =
        if i < 0 then acc
        else horner (i - 1) (FiniteField.add (f, FiniteField.mul (f, acc, img), FiniteField.ofInt (f, Vector.sub (cs, i))))
    in
      horner (n - 1) (FiniteField.zero f)
    end

  fun ffmap (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, gx) = expect2 "ffmap" xs
    in
      case (gm, gx) of
          (PariGen.GVec mv, PariGen.GFfElt (fx, ex)) =>
            if Vector.length mv = 2 then
              case (Vector.sub (mv, 0), Vector.sub (mv, 1)) of
                  (PariGen.GFfElt (fSrc, _), PariGen.GFfElt (fDst, img)) =>
                    if not (sameFiniteField (fx, fSrc)) then
                      MathError.raiseError (MathError.RingMismatch, "PariPart1.ffmap", "element not in morphism domain")
                    else
                      PariGen.GFfElt (fDst, evalFfMap (fDst, img, fSrc, ex))
                | _ => argErr ("ffmap", "invalid finite field morphism")
            else argErr ("ffmap", "invalid finite field morphism")
        | _ => argErr ("ffmap", "expected (m, x)")
    end

  fun ffcompomap (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm1, gm2) = expect2 "ffcompomap" xs
    in
      case (gm1, gm2) of
          (PariGen.GVec mv1, PariGen.GVec mv2) =>
            if Vector.length mv1 = 2 andalso Vector.length mv2 = 2 then
              case (Vector.sub (mv1, 0), Vector.sub (mv1, 1), Vector.sub (mv2, 0), Vector.sub (mv2, 1)) of
                  (PariGen.GFfElt (fMid, _), PariGen.GFfElt (fDst, img1),
                   PariGen.GFfElt (fSrc, _), PariGen.GFfElt (fMid2, img2)) =>
                    if not (sameFiniteField (fMid, fMid2)) then
                      MathError.raiseError (MathError.RingMismatch, "PariPart1.ffcompomap", "morphism domain/codomain mismatch")
                    else
                      PariGen.GVec (Vector.fromList [PariGen.GFfElt (fSrc, FiniteField.gen fSrc),
                                                      PariGen.GFfElt (fDst, evalFfMap (fDst, img1, fMid, img2))])
                | _ => argErr ("ffcompomap", "invalid morphisms")
            else argErr ("ffcompomap", "invalid morphisms")
        | _ => argErr ("ffcompomap", "expected two morphisms")
    end

  fun ffinvmap (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "ffinvmap" xs of
        PariGen.GVec mv =>
          if Vector.length mv = 2 then
            case (Vector.sub (mv, 0), Vector.sub (mv, 1)) of
                (PariGen.GFfElt (fSrc, _), PariGen.GFfElt (fDst, img)) =>
                  let
                    val p = FiniteField.prime fSrc
                    val d = FiniteField.degree fSrc
                  in
                    if p <> FiniteField.prime fDst orelse d <> FiniteField.degree fDst then
                      argErr ("ffinvmap", "partial inverse requires isomorphism")
                    else
                      let
                        val r = Zn.make p
                        val fc =
                          case Zn.fieldCtxOpt r of
                              SOME f0 => f0
                            | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1.ffinvmap", "characteristic must be prime")
                        fun padCoeffs (cs : IntInf.int vector) : Zn.elem vector =
                          Vector.tabulate (d, fn i =>
                            if i < Vector.length cs then Zn.ofInt (r, Vector.sub (cs, i))
                            else Zn.zero r)
                        fun buildPowers (k, cur, acc) =
                          if k >= d then Vector.fromList (List.rev acc)
                          else
                            let val col = padCoeffs (FiniteField.toCoeffs (fDst, cur))
                            in buildPowers (k + 1, FiniteField.mul (fDst, cur, img), col :: acc) end
                        val cols = buildPowers (0, FiniteField.one fDst, [])
                        val mat = Vector.tabulate (d, fn i =>
                          Vector.tabulate (d, fn j => Vector.sub (Vector.sub (cols, j), i)))
                        val rhsVec = padCoeffs (FiniteField.toCoeffs (fDst, FiniteField.gen fDst))
                        val rhs = Vector.tabulate (d, fn i => Vector.fromList [Vector.sub (rhsVec, i)])
                      in
                        case MatCtx.solveRightOpt fc (mat, rhs) of
                            NONE => argErr ("ffinvmap", "morphism is not invertible")
                          | SOME sol =>
                              let
                                val invCoeffs = Vector.tabulate (d, fn k =>
                                  Zn.lift (Vector.sub (Vector.sub (sol, k), 0)))
                                val invImg = FiniteField.fromCoeffs (fSrc, invCoeffs)
                              in
                                PariGen.GVec (Vector.fromList [PariGen.GFfElt (fDst, FiniteField.gen fDst),
                                                                PariGen.GFfElt (fSrc, invImg)])
                              end
                      end
                  end
              | _ => argErr ("ffinvmap", "invalid morphism")
          else argErr ("ffinvmap", "invalid morphism")
      | _ => argErr ("ffinvmap", "expected morphism")

  fun ffmaprel (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, gp) = expect2 "ffmaprel" xs
    in
      case gm of
          PariGen.GVec mv =>
            if Vector.length mv = 2 then
              case (Vector.sub (mv, 0), Vector.sub (mv, 1)) of
                  (PariGen.GFfElt (fSrc, _), PariGen.GFfElt (fDst, img)) =>
                    (case gp of
                         PariGen.GPol (vName, cs) =>
                           let
                             fun mapCoeff (PariGen.GFfElt (fc, e)) =
                                   if sameFiniteField (fc, fSrc) then
                                     PariGen.GFfElt (fDst, evalFfMap (fDst, img, fSrc, e))
                                   else
                                     MathError.raiseError (MathError.RingMismatch, "PariPart1.ffmaprel", "coefficient not in morphism domain")
                               | mapCoeff (PariGen.GInt k) = PariGen.GFfElt (fDst, FiniteField.ofInt (fDst, k))
                               | mapCoeff (PariGen.GIntMod (_, e)) = PariGen.GFfElt (fDst, FiniteField.ofInt (fDst, Zn.lift e))
                               | mapCoeff _ = argErr ("ffmaprel", "expected t_FFELT coeffs")
                           in
                             trimPol (vName, Vector.map mapCoeff cs)
                           end
                       | _ => argErr ("ffmaprel", "expected t_POL"))
                | _ => argErr ("ffmaprel", "invalid morphism")
            else argErr ("ffmaprel", "invalid morphism")
        | _ => argErr ("ffmaprel", "expected (m, T)")
    end

  fun ispolygonal (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gs) = expect2 "ispolygonal" xs
    in
      case MathBits.isPolygonal (asInt "ispolygonal" gx, asInt "ispolygonal" gs) of
          SOME _ => PariGen.GInt (IntInf.fromInt 1)
        | NONE => PariGen.GInt (IntInf.fromInt 0)
    end

  fun ispower (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gkOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, b] => (a, SOME (asSmallInt "ispower" b))
          | _ => argErr ("ispower", "expected (x) or (x, k)")
      fun strip2 k = if k > 0 andalso k mod 2 = 0 then strip2 (k div 2) else k
    in
      case gkOpt of
          SOME k =>
            if k <= 0 then
              MathError.raiseError (MathError.Domain, "PariPart1.ispower", "exponent k must be >= 1")
            else if k = 1 then
              (case gx of
                   PariGen.GInt _ => PariGen.GInt (IntInf.fromInt 1)
                 | PariGen.GFrac _ => PariGen.GInt (IntInf.fromInt 1)
                 | _ => argErr ("ispower", "expected t_INT or t_FRAC"))
            else
              (case gx of
                   PariGen.GInt n =>
                     boolToGen (Option.isSome (MathBits.isPower (n, SOME k)))
                 | PariGen.GFrac q =>
                     boolToGen (Option.isSome (MathBits.isPower (Rational.num q, SOME k))
                                andalso Option.isSome (MathBits.isPower (Rational.den q, SOME k)))
                 | _ => argErr ("ispower", "expected t_INT or t_FRAC"))
        | NONE =>
            (case gx of
                 PariGen.GInt n =>
                   (case MathBits.isPower (n, NONE) of
                        SOME (k, _) => PariGen.GInt (IntInf.fromInt k)
                      | NONE => PariGen.GInt (IntInf.fromInt 0))
               | PariGen.GFrac q =>
                   let
                     val num = Rational.num q
                     val den = Rational.den q
                     val absNum = IntInf.abs num
                   in
                     if num = IntInf.fromInt 0 orelse (absNum = IntInf.fromInt 1 andalso den = IntInf.fromInt 1) then
                       PariGen.GInt (IntInf.fromInt 0)
                     else if absNum = IntInf.fromInt 1 then
                       let
                         val kd = case MathBits.isPower (den, NONE) of SOME (k, _) => k | NONE => 1
                         val k = if IntInf.< (num, IntInf.fromInt 0) then strip2 kd else kd
                       in
                         PariGen.GInt (IntInf.fromInt (if k > 1 then k else 0))
                       end
                     else if den = IntInf.fromInt 1 then
                       let
                         val kn = case MathBits.isPower (absNum, NONE) of SOME (k, _) => k | NONE => 1
                         val k = if IntInf.< (num, IntInf.fromInt 0) then strip2 kn else kn
                       in
                         PariGen.GInt (IntInf.fromInt (if k > 1 then k else 0))
                       end
                     else
                       let
                         val kn = case MathBits.isPower (absNum, NONE) of SOME (k, _) => k | NONE => 1
                         val kd = case MathBits.isPower (den, NONE) of SOME (k, _) => k | NONE => 1
                         val g0 = IntInf.toInt (FactorInt.gcd (IntInf.fromInt kn, IntInf.fromInt kd))
                         val g = if IntInf.< (num, IntInf.fromInt 0) then strip2 g0 else g0
                       in
                         PariGen.GInt (IntInf.fromInt (if g > 1 then g else 0))
                       end
                   end
               | _ => argErr ("ispower", "expected t_INT or t_FRAC"))
    end

  fun issquare (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "issquare" xs of
        PariGen.GInt n => boolToGen (Option.isSome (MathBits.isSquare n))
      | PariGen.GFrac q =>
          boolToGen (Option.isSome (MathBits.isSquare (Rational.num q))
                     andalso Option.isSome (MathBits.isSquare (Rational.den q)))
      | _ => argErr ("issquare", "expected t_INT or t_FRAC")

  fun isprime (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    boolToGen (Prime.isPrime (asInt "isprime" (expect1 "isprime" xs)))

  fun ispseudoprime (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    boolToGen (Prime.isPseudoPrime (asInt "ispseudoprime" (expect1 "ispseudoprime" xs)))

  fun isprimepower (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case Prime.isPrimePower (asInt "isprimepower" (expect1 "isprimepower" xs)) of
        SOME (_, k) => PariGen.GInt (IntInf.fromInt k)
      | NONE => PariGen.GInt (IntInf.fromInt 0)

  fun ispseudoprimepower (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case Prime.isPseudoPrimePower (asInt "ispseudoprimepower" (expect1 "ispseudoprimepower" xs)) of
        SOME (_, k) => PariGen.GInt (IntInf.fromInt k)
      | NONE => PariGen.GInt (IntInf.fromInt 0)

  fun logint (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gb) = expect2 "logint" xs
      val (e, _) = MathBits.logInt (asInt "logint" gx, asInt "logint" gb)
    in
      PariGen.GInt (IntInf.fromInt e)
    end

  fun nextprime (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (Prime.nextPrime (asInt "nextprime" (expect1 "nextprime" xs)))

  fun precprime (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case Prime.precPrime (asInt "precprime" (expect1 "precprime" xs)) of
        SOME p => PariGen.GInt p
      | NONE => PariGen.GInt (IntInf.fromInt 0)

  fun prime (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (Prime.nthPrime (asSmallInt "prime" (expect1 "prime" xs)))

  fun primes (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "primes" xs of
        gn as PariGen.GInt _ =>
          let
            val n = asSmallInt "primes" gn
          in
            if n < 0 then MathError.raiseError (MathError.Domain, "PariPart1.primes", "count must be >= 0")
            else if n = 0 then PariGen.GVec (Vector.fromList [])
            else
              (checkBudgetCount (#budget c, "PariPart1.primes", n);
               PariGen.GVec (Vector.map PariGen.GInt (Prime.firstPrimes n)))
          end
      | PariGen.GVec v =>
          if Vector.length v = 2 then
            PariGen.GVec (Vector.map PariGen.GInt
              (Prime.primesInRange (asInt "primes" (Vector.sub (v, 0)),
                                    asInt "primes" (Vector.sub (v, 1)))))
          else argErr ("primes", "expected [lo, hi]")
      | _ => argErr ("primes", "expected integer n or [lo, hi]")

  fun primepi (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (Prime.primePi (asInt "primepi" (expect1 "primepi" xs)))

  fun primecert (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val n =
        case xs of
            [gn] => asInt "primecert" gn
          | [gn, _] => asInt "primecert" gn
          | _ => argErr ("primecert", "expected (n) or (n, flag)")
    in
      case Prime.provePrime n of
          SOME cert => PariGen.GPrimeCert cert
        | NONE => PariGen.GInt (IntInf.fromInt 0)
    end

  fun primecertexport (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gcert, fmt) =
        case xs of
            [gc] => (gc, Prime.CertPari)
          | [gc, gf] =>
              let val f = asSmallInt "primecertexport" gf
              in (gc, if f = 0 then Prime.CertPari else if f = 1 then Prime.CertPrimo else Prime.CertJson) end
          | _ => argErr ("primecertexport", "expected (cert) or (cert, format)")
      val cert = case gcert of PariGen.GPrimeCert c0 => c0 | _ => argErr ("primecertexport", "expected primality cert")
    in
      PariGen.GStr (Prime.exportCert (fmt, cert))
    end

  fun primecertisvalid (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "primecertisvalid" xs of
        PariGen.GPrimeCert cert => boolToGen (Prime.verifyCert cert)
      | _ => argErr ("primecertisvalid", "expected primality cert")

  fun primeisregular (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    boolToGen (Prime.isRegularPrime (asInt "primeisregular" (expect1 "primeisregular" xs)))

  fun randomprime (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (bound, congOpt) =
        case xs of
            [] => (IntInf.<< (IntInf.fromInt 1, Word.fromInt 31), NONE)
          | [gb] => (asInt "randomprime" gb, NONE)
          | [gb, PariGen.GIntMod (r, e)] => (asInt "randomprime" gb, SOME (Zn.lift e, Zn.modulus r))
          | _ => argErr ("randomprime", "expected (), (N), or (N, Mod(a, q))")
      val (p, _) = Prime.randomPrime (#rng c, bound, congOpt)
    in
      PariGen.GInt p
    end

  fun sqrtint (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (#1 (MathBits.sqrtInt (asInt "sqrtint" (expect1 "sqrtint" xs))))

  fun sqrtnint (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gx, gn) = expect2 "sqrtnint" xs
    in PariGen.GInt (MathBits.sqrtnInt (asInt "sqrtnint" gx, asSmallInt "sqrtnint" gn)) end

  fun sumdigits (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (x, b) =
        case xs of
            [gx] => (asInt "sumdigits" gx, IntInf.fromInt 10)
          | [gx, gb] => (asInt "sumdigits" gx, asInt "sumdigits" gb)
          | _ => argErr ("sumdigits", "expected (x) or (x, b)")
    in
      PariGen.GInt (MathBits.sumDigits (x, b))
    end

  (* ---- Programming (12 Wave-B math iterators) ---- *)

  fun facToGen (fac : FactorInt.factorization) : PariGen.gen =
    PariGen.GMat (Vector.fromList
      (List.map (fn (p, e) => Vector.fromList [PariGen.GInt p, PariGen.GInt (IntInf.fromInt e)]) (#factors fac)))

  fun forprime (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let
      val (lo, hiOpt, emptyRange) =
        case xs of
            [PariGen.GInf sgn] =>
              if sgn > 0 then (IntInf.fromInt 2, NONE, false)
              else (IntInf.fromInt 2, SOME (IntInf.fromInt 0), true)
          | [a] => (IntInf.fromInt 2, SOME (asInt "forprime" a), false)
          | [a, b] =>
              (case b of
                   PariGen.GInf sgn =>
                     if sgn > 0 then (asInt "forprime" a, NONE, false)
                     else (IntInf.fromInt 2, SOME (IntInf.fromInt 0), true)
                 | _ => (asInt "forprime" a, SOME (asInt "forprime" b), false))
          | _ => argErr ("forprime", "expected (b) or (a, b)")
    in
      if emptyRange then ()
      else MathIter.app (fn p => body (PariGen.GInt p)) (MathIter.primes (lo, hiOpt))
    end

  fun forprimestep (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let
      fun parseHi oper b =
        case b of
            PariGen.GInf sgn => if sgn > 0 then (NONE, false) else (SOME (IntInf.fromInt 0), true)
          | _ => (SOME (asInt oper b), false)
      val (lo, hiOpt, emptyRange, res, m) =
        case xs of
            [a, b, PariGen.GIntMod (r, e)] =>
              let val (ho, er) = parseHi "forprimestep" b
              in (asInt "forprimestep" a, ho, er, Zn.lift e, Zn.modulus r) end
          | [a, b, gs] =>
              let val (ho, er) = parseHi "forprimestep" b
              in (asInt "forprimestep" a, ho, er, asInt "forprimestep" a, asInt "forprimestep" gs) end
          | _ => argErr ("forprimestep", "expected (a, b, q)")
    in
      if emptyRange then ()
      else MathIter.app (fn p => body (PariGen.GInt p)) (MathIter.primeStep (lo, hiOpt, res, m))
    end

  fun forcomposite (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let
      val (lo, hiOpt, emptyRange) =
        case xs of
            [a, b] =>
              (case b of
                   PariGen.GInf sgn =>
                     if sgn > 0 then (asInt "forcomposite" a, NONE, false)
                     else (IntInf.fromInt 4, SOME (IntInf.fromInt 0), true)
                 | _ => (asInt "forcomposite" a, SOME (asInt "forcomposite" b), false))
          | _ => argErr ("forcomposite", "expected (a, b)")
    in
      if emptyRange then ()
      else MathIter.app (fn n => body (PariGen.GInt n)) (MathIter.composites (lo, hiOpt))
    end

  fun fordiv (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let val n = asInt "fordiv" (expect1 "fordiv" xs)
    in MathIter.app (fn d => body (PariGen.GInt d)) (MathIter.divisors n) end

  fun fordivfactored (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let val n = asInt "fordivfactored" (expect1 "fordivfactored" xs)
    in
      MathIter.app (fn (d, fac) =>
        body (PariGen.GVec (Vector.fromList [PariGen.GInt d, facToGen fac])))
        (MathIter.divisorsFactored n)
    end

  fun forfactored (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let val (a, b) = expect2 "forfactored" xs
    in
      MathIter.app (fn (n, fac) =>
        body (PariGen.GVec (Vector.fromList [PariGen.GInt n, facToGen fac])))
        (MathIter.factored (asInt "forfactored" a, asInt "forfactored" b))
    end

  fun forsquarefree (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let val (a, b) = expect2 "forsquarefree" xs
    in
      MathIter.app (fn (n, fac) =>
        body (PariGen.GVec (Vector.fromList [PariGen.GInt n, facToGen fac])))
        (MathIter.squareFree (asInt "forsquarefree" a, asInt "forsquarefree" b))
    end

  fun forpart (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let val (k, opts) = parsePartOpts "forpart" xs
    in MathIter.app (fn p => body (PariGen.GVecSmall p)) (MathIter.parts (opts, k)) end

  fun forperm (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let val n = asSmallInt "forperm" (expect1 "forperm" xs)
    in MathIter.app (fn p => body (PariGen.GVecSmall (Perm.toImages p))) (MathIter.perms n) end

  fun abGrpFromGen (oper : string) (g : PariGen.gen) : AbelianGroup.t =
    case g of
        PariGen.GZnStar zs => ZnStar.abelianGroup zs
      | _ => AbelianGroup.fromInvariants (0, List.map (asInt oper) (asVecList oper g))

  fun subgroupToGen (sub : AbelianGroup.subgroup) : PariGen.gen =
    let
      val rows = #hnfRows sub
      val m = Vector.length rows
    in
      if m = 0 then PariGen.GMat (Vector.fromList [])
      else
        let
          val k = Vector.length (Vector.sub (rows, 0))
        in
          if k = 0 then PariGen.GMat (Vector.fromList [])
          else
            PariGen.GMat (Vector.tabulate (k, fn r =>
              Vector.tabulate (m, fn c =>
                PariGen.GInt (Vector.sub (Vector.sub (rows, m - 1 - c), k - 1 - r)))))
        end
    end

  fun forsubgroup (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let
      val (grp, bOpt, exact) =
        case xs of
            [gg] => (abGrpFromGen "forsubgroup" gg, NONE, false)
          | [gg, gb] =>
              (case gb of
                   PariGen.GInt b => (abGrpFromGen "forsubgroup" gg, SOME b, false)
                 | PariGen.GVec v =>
                     if Vector.length v = 1 then
                       (abGrpFromGen "forsubgroup" gg, SOME (asInt "forsubgroup" (Vector.sub (v, 0))), true)
                     else argErr ("forsubgroup", "expected [bound]")
                 | _ => argErr ("forsubgroup", "invalid bound"))
          | _ => argErr ("forsubgroup", "expected (G) or (G, bound)")
    in
      MathIter.app (fn s => body (subgroupToGen s))
        (MathIter.subgroups {bound = bOpt, exactIndex = exact} grp)
    end

  fun subgrouplist (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (grp, bOpt, exact) =
        case xs of
            [gg] => (abGrpFromGen "subgrouplist" gg, NONE, false)
          | [gg, gb] =>
              (case gb of
                   PariGen.GInt b => (abGrpFromGen "subgrouplist" gg, SOME b, false)
                 | PariGen.GVec v =>
                     if Vector.length v = 1 then
                       (abGrpFromGen "subgrouplist" gg, SOME (asInt "subgrouplist" (Vector.sub (v, 0))), true)
                     else argErr ("subgrouplist", "expected [bound]")
                 | _ => argErr ("subgrouplist", "invalid bound"))
          | _ => argErr ("subgrouplist", "expected (G) or (G, bound)")
      val subs = AbelianGroup.subgroupList {bound = bOpt, exactIndex = exact} grp
    in
      PariGen.GVec (Vector.fromList (List.map subgroupToGen subs))
    end

  fun forsubset (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let
      val (n, kOpt) =
        case xs of
            [PariGen.GVec v] =>
              if Vector.length v = 2 then
                (asSmallInt "forsubset" (Vector.sub (v, 0)), SOME (asSmallInt "forsubset" (Vector.sub (v, 1))))
              else argErr ("forsubset", "expected (n), (n, k), or ([n, k])")
          | [gn] => (asSmallInt "forsubset" gn, NONE)
          | [gn, gk] => (asSmallInt "forsubset" gn, SOME (asSmallInt "forsubset" gk))
          | _ => argErr ("forsubset", "expected (n), (n, k), or ([n, k])")
    in
      MathIter.app (fn s => body (PariGen.GVecSmall s)) (MathIter.subsets (n, kOpt))
    end

  fun forvec (_ : PariGen.ctx) (xs : args) (body : PariGen.gen -> unit) : unit =
    let
      val (gv, ordFlag) =
        case xs of
            [a] => (a, 0)
          | [a, gf] => (a, asSmallInt "forvec" gf)
          | _ => argErr ("forvec", "expected (v) or (v, flag)")
      val pairs = List.map (fn item =>
        let val bs = asVecList "forvec" item
        in case bs of
               [lo, hi] => (asInt "forvec" lo, asInt "forvec" hi)
             | _ => argErr ("forvec", "expected [lo, hi] pair")
        end) (asVecList "forvec" gv)
    in
      MathIter.app (fn v => body (PariGen.GVec (Vector.map PariGen.GInt v)))
        (MathIter.vecs {bounds = Vector.fromList pairs, ordering = ordFlag})
    end

  (* ---- Quadratic binary forms (13 Wave-B Qfb functions) ---- *)

  fun asQfb (oper : string) (g : PariGen.gen) : Qfb.t =
    case g of
        PariGen.GQfb q => q
      | _ => argErr (oper, "expected t_QFB")

  fun qfbclassno (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gd] => PariGen.GInt (Qfb.classNo (asInt "qfbclassno" gd))
      | [gd, gf] =>
          let val _ = asSmallInt "qfbclassno" gf
          in PariGen.GInt (Qfb.classNo (asInt "qfbclassno" gd)) end
      | _ => argErr ("qfbclassno", "expected (D) or (D, flag)")

  fun qfbhclassno (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    ratToGen (Qfb.hurwitzClassNo (asInt "qfbhclassno" (expect1 "qfbhclassno" xs)))

  fun qfbcomp (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "qfbcomp" xs
    in PariGen.GQfb (Qfb.comp (asQfb "qfbcomp" a, asQfb "qfbcomp" b)) end

  fun qfbcompraw (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "qfbcompraw" xs
    in PariGen.GQfb (Qfb.compRaw (asQfb "qfbcompraw" a, asQfb "qfbcompraw" b)) end

  fun qfbnucomp (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b, l) = expect3 "qfbnucomp" xs
    in PariGen.GQfb (Qfb.nucomp (asQfb "qfbnucomp" a, asQfb "qfbnucomp" b, asInt "qfbnucomp" l)) end

  fun qfbnupow (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gq, gn, gl) =
        case xs of
            [q, n] => (q, n, PariGen.GInt (IntInf.fromInt 0))
          | [q, n, l] => (q, n, l)
          | _ => argErr ("qfbnupow", "expected (x, n) or (x, n, L)")
    in
      PariGen.GQfb (Qfb.nupow (asQfb "qfbnupow" gq, asInt "qfbnupow" gn, asInt "qfbnupow" gl))
    end

  fun qfbpow (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, n) = expect2 "qfbpow" xs
    in PariGen.GQfb (Qfb.pow (asQfb "qfbpow" a, asInt "qfbpow" n)) end

  fun qfbpowraw (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, n) = expect2 "qfbpowraw" xs
    in PariGen.GQfb (Qfb.powRaw (asQfb "qfbpowraw" a, asInt "qfbpowraw" n)) end

  fun qfbprimeform (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (d, p) = expect2 "qfbprimeform" xs
    in
      case Qfb.primeForm (asInt "qfbprimeform" d, asInt "qfbprimeform" p) of
          SOME q => PariGen.GQfb q
        | NONE => argErr ("qfbprimeform", "no prime form of discriminant D at p")
    end

  fun qfbred (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val q = case xs of [a] => a | [a, _] => a | _ => argErr ("qfbred", "expected 1 or 2 arguments")
    in
      PariGen.GQfb (Qfb.red (asQfb "qfbred" q))
    end

  fun qfbredsl2 (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val q = case xs of [a] => a | [a, _] => a | _ => argErr ("qfbredsl2", "expected 1 or 2 arguments")
      val (redQ, m) = Qfb.redSl2 (asQfb "qfbredsl2" q)
      val sl2Mat = PariGen.GMat (Vector.fromList [
        Vector.fromList [PariGen.GInt (#u00 m), PariGen.GInt (#u01 m)],
        Vector.fromList [PariGen.GInt (#u10 m), PariGen.GInt (#u11 m)]])
    in
      PariGen.GVec (Vector.fromList [PariGen.GQfb redQ, sl2Mat])
    end

  fun qfbcornacchia (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (d, n) = expect2 "qfbcornacchia" xs
    in
      case Qfb.cornacchia (asInt "qfbcornacchia" d, asInt "qfbcornacchia" n) of
          SOME (x, y) => PariGen.GVec (Vector.fromList [PariGen.GInt x, PariGen.GInt y])
        | NONE => PariGen.GVec (Vector.fromList [])
    end

  fun qfbsolve (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (q, n, flag) =
        case xs of
            [a, b] => (asQfb "qfbsolve" a, asInt "qfbsolve" b, false)
          | [a, b, f] => (asQfb "qfbsolve" a, asInt "qfbsolve" b, asBoolFlag "qfbsolve" f)
          | _ => argErr ("qfbsolve", "expected (Q, n) or (Q, n, flag)")
      val sols = Qfb.solve (q, n, flag)
    in
      if flag then
        PariGen.GVec (Vector.fromList (List.map (fn (x, y) => PariGen.GVec (Vector.fromList [PariGen.GInt x, PariGen.GInt y])) sols))
      else
        case sols of
            [] => PariGen.GInt (IntInf.fromInt 0)
          | (x, y) :: _ => PariGen.GVec (Vector.fromList [PariGen.GInt x, PariGen.GInt y])
    end

  (* ---- Znstar & Conrey Dirichlet characters (27 functions) ---- *)

  fun asZnStarGroup (oper : string) (g : PariGen.gen) : ZnStar.group =
    case g of
        PariGen.GZnStar zs => zs
      | PariGen.GInt n => ZnStar.init n
      | _ => argErr (oper, "expected znstar group or integer modulus")

  fun dcharToCol (g : ZnStar.group, chi : ZnStar.dchar) : PariGen.gen =
    PariGen.GVec (Vector.fromList (List.map PariGen.GInt (List.rev (ZnStar.charExps (g, chi)))))

  fun asZnChar (oper : string) (g : ZnStar.group, chiG : PariGen.gen) : ZnStar.dchar =
    case chiG of
        PariGen.GInt m => ZnStar.conreyChar (g, m)
      | PariGen.GCol v => ZnStar.charFromVec (g, List.rev (Vector.foldr (fn (x, acc) => asInt oper x :: acc) [] v))
      | PariGen.GVec v =>
          if Vector.length v = 2 then
            case Vector.sub (v, 0) of
                PariGen.GZnStar g2 =>
                  if ZnStar.modulus g2 <> ZnStar.modulus g then
                    MathError.raiseError (MathError.RingMismatch, "PariPart1." ^ oper, "character modulus mismatch")
                  else asZnChar oper (g2, Vector.sub (v, 1))
              | _ => ZnStar.charFromVec (g, List.rev (Vector.foldr (fn (x, acc) => asInt oper x :: acc) [] v))
          else ZnStar.charFromVec (g, List.rev (Vector.foldr (fn (x, acc) => asInt oper x :: acc) [] v))
      | _ => argErr (oper, "expected character vector or Conrey integer")

  fun unpackGroupChar (oper : string) (xs : args) : ZnStar.group * ZnStar.dchar =
    case xs of
        [PariGen.GVec v] =>
          if Vector.length v = 2 then
            let val g = asZnStarGroup oper (Vector.sub (v, 0))
            in (g, asZnChar oper (g, Vector.sub (v, 1))) end
          else argErr (oper, "expected [G, chi]")
      | [gg, gchi] =>
          let val g = asZnStarGroup oper gg
          in (g, asZnChar oper (g, gchi)) end
      | _ => argErr (oper, "expected (G, chi) or ([G, chi])")

  fun kronecker (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (a, b) = expect2 "kronecker" xs
    in PariGen.GInt (IntInf.fromInt (ArithFn.kronecker (asInt "kronecker" a, asInt "kronecker" b))) end

  fun znstar (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, _) =
        case xs of
            [gn] => (asInt "znstar" gn, 1)
          | [gn, gf] => (asInt "znstar" gn, asSmallInt "znstar" gf)
          | _ => argErr ("znstar", "expected (n) or (n, flag)")
    in
      PariGen.GZnStar (ZnStar.init n)
    end

  fun znprimroot (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val n = asInt "znprimroot" (expect1 "znprimroot" xs)
    in
      case ZnStar.primRoot n of
          SOME g => let val r = Zn.make n in PariGen.GIntMod (r, Zn.ofInt (r, g)) end
        | NONE => argErr ("znprimroot", "group is not cyclic")
    end

  fun znorder (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (a, n, oOpt) =
        case xs of
            [PariGen.GIntMod (r, e)] => (Zn.lift e, Zn.modulus r, NONE)
          | [PariGen.GIntMod (r, e), _] => (Zn.lift e, Zn.modulus r, NONE)
          | [ga, gn] => (asInt "znorder" ga, asInt "znorder" gn, NONE)
          | _ => argErr ("znorder", "expected Mod(a, n) or (a, n)")
    in
      PariGen.GInt (ZnStar.elemOrder (a, n, oOpt))
    end

  fun znlog (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (x, base, n) =
        case xs of
            [PariGen.GIntMod (r1, ex), PariGen.GIntMod (r2, eb)] =>
              if Zn.modulus r1 <> Zn.modulus r2 then
                MathError.raiseError (MathError.RingMismatch, "PariPart1.znlog", "moduli must match")
              else (Zn.lift ex, Zn.lift eb, Zn.modulus r1)
          | [PariGen.GIntMod (r1, ex), PariGen.GIntMod (r2, eb), _] =>
              if Zn.modulus r1 <> Zn.modulus r2 then
                MathError.raiseError (MathError.RingMismatch, "PariPart1.znlog", "moduli must match")
              else (Zn.lift ex, Zn.lift eb, Zn.modulus r1)
          | [gx, gb, gn] => (asInt "znlog" gx, asInt "znlog" gb, asInt "znlog" gn)
          | _ => argErr ("znlog", "expected (x, g) or (x, g, n)")
    in
      case ZnStar.dlog (x, base, n, NONE) of
          SOME k => PariGen.GInt k
        | NONE => PariGen.GVec (Vector.fromList [])
    end

  fun zncoppersmith (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gm, gx, bOpt) =
        case xs of
            [a, b, c0] => (a, b, c0, NONE)
          | [a, b, c0, d] => (a, b, c0, SOME (asRat "zncoppersmith" d))
          | _ => argErr ("zncoppersmith", "expected 3 or 4 arguments")
      val (_, ip) = genToIntPoly "zncoppersmith" gp
      val roots = ZnStar.coppersmith {polyCoeffs = IntPoly.toCoeffs ip,
                                      modulus = asInt "zncoppersmith" gm,
                                      xBound = asInt "zncoppersmith" gx,
                                      betaOpt = bOpt}
    in
      PariGen.GVec (Vector.fromList (List.map PariGen.GInt roots))
    end

  fun znsubgroupgenerators (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, gsub) = expect2 "znsubgroupgenerators" xs
      val g = asZnStarGroup "znsubgroupgenerators" gg
      val cols = genToIntMat "znsubgroupgenerators" gsub
      val nr = IntMat.rows cols
      val nc = IntMat.cols cols
      val _ =
        if nr <> nc then
          MathError.raiseError (MathError.DimensionMismatch, "PariPart1.znsubgroupgenerators", "subgroup HNF matrix must be square")
        else ()
      val ascRows = Vector.tabulate (nc, fn i =>
        Vector.tabulate (nr, fn j => IntMat.sub (cols, nr - 1 - j, nc - 1 - i)))
      val idx = if nr = 0 then IntInf.fromInt 1 else IntInf.abs (IntMat.det cols)
      val sub : AbelianGroup.subgroup = {index = SOME idx, hnfRows = ascRows}
      val r = Zn.make (ZnStar.modulus g)
    in
      PariGen.GVec (Vector.fromList (List.map (fn x => PariGen.GIntMod (r, Zn.ofInt (r, x)))
                                     (ZnStar.subgroupGenerators (g, sub))))
    end

  fun znchar (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GIntMod (r, e)] =>
          let val g = ZnStar.init (Zn.modulus r)
          in PariGen.GVec (Vector.fromList [PariGen.GZnStar g, dcharToCol (g, ZnStar.conreyChar (g, Zn.lift e))]) end
      | [PariGen.GInt d] =>
          let
            val r4 = IntInf.mod (d, IntInf.fromInt 4)
            val _ =
              if d = IntInf.fromInt 0 orelse (r4 <> IntInf.fromInt 0 andalso r4 <> IntInf.fromInt 1) then
                MathError.raiseError (MathError.Domain, "PariPart1.znchar", "D must be a nonzero discriminant (D mod 4 in {0, 1})")
              else ()
            val n = IntInf.abs d
            val g = ZnStar.init n
            val cycs = AbelianGroup.invariants (ZnStar.abelianGroup g)
            val gens = ZnStar.gens g
            val exps =
              ListPair.map (fn (genI, cycI) =>
                if ArithFn.kronecker (d, genI) = ~1 then IntInf.quot (cycI, IntInf.fromInt 2)
                else IntInf.fromInt 0) (gens, cycs)
            val chi = ZnStar.charFromVec (g, exps)
          in
            PariGen.GVec (Vector.fromList [PariGen.GZnStar g, dcharToCol (g, chi)])
          end
      | [gg, gchi] =>
          let val g = asZnStarGroup "znchar" gg
              val chi = asZnChar "znchar" (g, gchi)
          in PariGen.GVec (Vector.fromList [PariGen.GZnStar g, dcharToCol (g, chi)]) end
      | _ => argErr ("znchar", "expected (D) or (G, chi)")

  fun znconreychar (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, gm) = expect2 "znconreychar" xs
      val g = asZnStarGroup "znconreychar" gg
      val chi = ZnStar.conreyChar (g, asInt "znconreychar" gm)
    in
      dcharToCol (g, chi)
    end

  fun znconreyexp (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gg, PariGen.GCol v] =>
          let
            val g = asZnStarGroup "znconreyexp" gg
            val logs = Vector.foldr (fn (x, acc) => asInt "znconreyexp" x :: acc) [] v
          in
            PariGen.GInt (ZnStar.conreyFromLog (g, logs))
          end
      | _ =>
          let val (g, chi) = unpackGroupChar "znconreyexp" xs
          in PariGen.GInt (ZnStar.conreyExp (g, chi)) end

  fun znconreylog (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, gm) = expect2 "znconreylog" xs
      val g = asZnStarGroup "znconreylog" gg
    in
      PariGen.GCol (Vector.fromList (List.map PariGen.GInt (ZnStar.conreyLog (g, asInt "znconreylog" gm))))
    end

  fun znconreyconductor (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, gm) = expect2 "znconreyconductor" xs
      val g = asZnStarGroup "znconreyconductor" gg
    in
      PariGen.GInt (ZnStar.conreyConductor (g, asInt "znconreyconductor" gm))
    end

  fun zncharconductor (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "zncharconductor" xs
    in PariGen.GInt (ZnStar.charConductor (g, chi)) end

  fun znchartoprimitive (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, chi) = unpackGroupChar "znchartoprimitive" xs
      val (g0, chi0) = ZnStar.charToPrimitive (g, chi)
    in
      PariGen.GVec (Vector.fromList [PariGen.GZnStar g0, dcharToCol (g0, chi0)])
    end

  fun zncharinduce (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, chi, newMod) =
        case xs of
            [a, b] =>
              let val (g0, chi0) = unpackGroupChar "zncharinduce" [a]
              in (g0, chi0, asInt "zncharinduce" b) end
          | [a, b, c0] =>
              let val g0 = asZnStarGroup "zncharinduce" a
              in (g0, asZnChar "zncharinduce" (g0, b), asInt "zncharinduce" c0) end
          | _ => argErr ("zncharinduce", "expected (G, chi, N) or ([G, chi], N)")
      val (g1, chi1) = ZnStar.charInduce (g, chi, newMod)
    in
      PariGen.GVec (Vector.fromList [PariGen.GZnStar g1, dcharToCol (g1, chi1)])
    end

  fun znchardecompose (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, chi, q) =
        case xs of
            [a, b] =>
              let val (g0, chi0) = unpackGroupChar "znchardecompose" [a]
              in (g0, chi0, asInt "znchardecompose" b) end
          | [a, b, c0] =>
              let val g0 = asZnStarGroup "znchardecompose" a
              in (g0, asZnChar "znchardecompose" (g0, b), asInt "znchardecompose" c0) end
          | _ => argErr ("znchardecompose", "expected (G, chi, Q)")
      val (cq, ccop) = ZnStar.charDecompose (g, chi, q)
    in
      PariGen.GVec (Vector.fromList [dcharToCol (g, cq), dcharToCol (g, ccop)])
    end

  fun zncharisodd (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "zncharisodd" xs
    in boolToGen (ZnStar.charIsOdd (g, chi)) end

  fun znchartokronecker (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "znchartokronecker" xs
    in
      case ZnStar.charToKronecker (g, chi) of
          SOME d => PariGen.GInt d
        | NONE => PariGen.GInt (IntInf.fromInt 0)
    end

  fun znchargauss (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, chi, a) =
        case xs of
            [gp, ga] =>
              let val (g0, chi0) = unpackGroupChar "znchargauss" [gp]
              in (g0, chi0, asInt "znchargauss" ga) end
          | [gg, gchi, ga] =>
              let val g0 = asZnStarGroup "znchargauss" gg
              in (g0, asZnChar "znchargauss" (g0, gchi), asInt "znchargauss" ga) end
          | [gp] =>
              let val (g0, chi0) = unpackGroupChar "znchargauss" [gp]
              in (g0, chi0, IntInf.fromInt 1) end
          | _ => argErr ("znchargauss", "expected (G, chi, a)")
    in
      cballToGen (ZnStar.charGauss (#bitPrec c) (g, chi, a))
    end

  fun chareval (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, chi, x, zOpt) =
        case xs of
            [PariGen.GVec v, gx, gz] =>
              let val (g0, chi0) = unpackGroupChar "chareval" [PariGen.GVec v]
              in (g0, chi0, asInt "chareval" gx, SOME gz) end
          | [gg, gchi, gx] =>
              let val g0 = asZnStarGroup "chareval" gg
              in (g0, asZnChar "chareval" (g0, gchi), asInt "chareval" gx, NONE) end
          | [gg, gchi, gx, gz] =>
              let val g0 = asZnStarGroup "chareval" gg
              in (g0, asZnChar "chareval" (g0, gchi), asInt "chareval" gx, SOME gz) end
          | [gp, gx] =>
              let val (g0, chi0) = unpackGroupChar "chareval" [gp]
              in (g0, chi0, asInt "chareval" gx, NONE) end
          | _ => argErr ("chareval", "expected (G, chi, x, [z])")
      val n = ZnStar.modulus g
    in
      if IntInf.abs (FactorInt.gcd (x, n)) <> 1 then
        (case zOpt of
             NONE => PariGen.GInt (IntInf.fromInt ~1)
           | SOME gz =>
               if isZeroGen gz then PariGen.GInt (IntInf.fromInt ~1)
               else PariGen.GInt (IntInf.fromInt 0))
      else
        let
          val q = ZnStar.charEvalRat (g, chi, x)
        in
          case zOpt of
              NONE => ratToGen q
            | SOME gz =>
                if isZeroGen gz then ratToGen q
                else
                  (case gz of
                       PariGen.GVec v =>
                         let
                           val len = IntInf.fromInt (Vector.length v)
                           val d = Rational.den q
                           val k = Rational.num q
                         in
                           if Vector.length v > 0 andalso IntInf.mod (len, d) = 0 then
                             let
                               val step = IntInf.div (len, d)
                               val idx = IntInf.toInt (IntInf.* (k, step))
                             in
                               if idx >= 0 andalso idx < Vector.length v then Vector.sub (v, idx)
                               else cballToGen (ZnStar.charEval (#bitPrec c) (g, chi, x))
                             end
                           else cballToGen (ZnStar.charEval (#bitPrec c) (g, chi, x))
                         end
                     | _ => cballToGen (ZnStar.charEval (#bitPrec c) (g, chi, x)))
        end
    end

  fun charmul (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, c1, c2) =
        case xs of
            [gg, gc1, gc2] =>
              let val g0 = asZnStarGroup "charmul" gg
              in (g0, asZnChar "charmul" (g0, gc1), asZnChar "charmul" (g0, gc2)) end
          | _ => argErr ("charmul", "expected (G, chi1, chi2)")
    in
      dcharToCol (g, ZnStar.charMul (g, c1, c2))
    end

  fun chardiv (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, c1, c2) =
        case xs of
            [gg, gc1, gc2] =>
              let val g0 = asZnStarGroup "chardiv" gg
              in (g0, asZnChar "chardiv" (g0, gc1), asZnChar "chardiv" (g0, gc2)) end
          | _ => argErr ("chardiv", "expected (G, chi1, chi2)")
    in
      dcharToCol (g, ZnStar.charDiv (g, c1, c2))
    end

  fun charconj (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "charconj" xs
    in dcharToCol (g, ZnStar.charConj (g, chi)) end

  fun charpow (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, chi, k) =
        case xs of
            [gg, gchi, gk] =>
              let val g0 = asZnStarGroup "charpow" gg
              in (g0, asZnChar "charpow" (g0, gchi), asInt "charpow" gk) end
          | [gp, gk] =>
              let val (g0, chi0) = unpackGroupChar "charpow" [gp]
              in (g0, chi0, asInt "charpow" gk) end
          | _ => argErr ("charpow", "expected (G, chi, k)")
    in
      dcharToCol (g, ZnStar.charPow (g, chi, k))
    end

  fun charorder (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "charorder" xs
    in PariGen.GInt (ZnStar.charOrder (g, chi)) end

  fun charker (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "charker" xs
    in subgroupToGen (ZnStar.charKer (g, chi)) end

  fun chargalois (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (g, chi) = unpackGroupChar "chargalois" xs
    in PariGen.GVec (Vector.fromList (List.map (fn ch => dcharToCol (g, ch)) (ZnStar.charGalois (g, chi)))) end

  (* ---- Polynomials, Series, and p-Adics (63 Poly + p-adic functions) ---- *)

  fun O (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [PariGen.GPol (v, cs)] =>
          let val d = Vector.length (trimPolyCoeffs cs) - 1
          in PariGen.GSer (v, if d >= 1 then d else 1, Vector.fromList []) end
      | [PariGen.GPol (v, _), gn] => PariGen.GSer (v, asSmallInt "O" gn, Vector.fromList [])
      | [PariGen.GSer (v, valn, _)] => PariGen.GSer (v, valn, Vector.fromList [])
      | [PariGen.GInt p] =>
          let val f = Padic.makeField p in PariGen.GPadic (f, Padic.zero (f, 1)) end
      | [PariGen.GInt p, gn] =>
          let val f = Padic.makeField p in PariGen.GPadic (f, Padic.zero (f, asSmallInt "O" gn)) end
      | [PariGen.GPadic (f, x)] =>
          PariGen.GPadic (f, Padic.zero (f, Padic.valuation x + Padic.relPrec x))
      | _ => argErr ("O", "expected (x), (x, n), (p), or (p, n)")

  fun polyVarName (g : PariGen.gen) : string =
    case g of
        PariGen.GPol (v, _) => v
      | PariGen.GSer (v, _, _) => v
      | PariGen.GRFrac (v, _, _) => v
      | PariGen.GPolMod (v, _, _) => v
      | _ => "x"

  fun optVarName (oper : string) (g : PariGen.gen) : string =
    case g of
        PariGen.GPol (vn, _) => vn
      | PariGen.GStr vn => vn
      | _ => argErr (oper, "expected variable name")

  fun deriv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, vOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gv] => (a, SOME (optVarName "deriv" gv))
          | _ => argErr ("deriv", "expected (x) or (x, v)")
      fun derivWithVar (g, vo) =
        case vo of
            NONE => deriv c [g]
          | SOME vn => deriv c [g, PariGen.GStr vn]
    in
      case gx of
          PariGen.GVec vec => PariGen.GVec (Vector.map (fn x => derivWithVar (x, vOpt)) vec)
        | PariGen.GCol vec => PariGen.GCol (Vector.map (fn x => derivWithVar (x, vOpt)) vec)
        | PariGen.GMat mat => PariGen.GMat (Vector.map (Vector.map (fn x => derivWithVar (x, vOpt))) mat)
        | g as PariGen.GPol (v, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let val dcs = trimPolyCoeffs (Vector.map (fn co => deriv c [co, PariGen.GStr vt]) cs)
                     in if Vector.length dcs = 0 then PariGen.GInt (IntInf.fromInt 0)
                        else PariGen.GPol (v, dcs)
                     end
                   else if isIntPolyGen g then intPolyToGen (v, IntPoly.deriv (#2 (genToIntPoly "deriv" g)))
                   else if isRatPolyGen g then ratPolyToGen (v, RatPoly.deriv (#2 (genToRatPoly "deriv" g)))
                   else trimPol (v, PolyCtx.deriv (genRingCtx c) cs)
               | NONE =>
                   if isIntPolyGen g then intPolyToGen (v, IntPoly.deriv (#2 (genToIntPoly "deriv" g)))
                   else if isRatPolyGen g then ratPolyToGen (v, RatPoly.deriv (#2 (genToRatPoly "deriv" g)))
                   else trimPol (v, PolyCtx.deriv (genRingCtx c) cs))
        | PariGen.GSer (v, valn, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let val (v2, cs2) = normalizeSerCoeffs (valn, Vector.map (fn co => deriv c [co, PariGen.GStr vt]) cs)
                     in PariGen.GSer (v, v2, cs2) end
                   else
                     let
                       val rctx = genRingCtx c
                       val s = PowerSeries.fromCoeffs rctx {valuation = valn, coeffs = cs}
                       val ds = PowerSeries.deriv rctx s
                       val v2 = PowerSeries.valuation ds
                       val rp = PowerSeries.relPrec ds
                       val (v3, cs3) = normalizeSerCoeffs (v2, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (ds, v2 + i)))
                     in
                       PariGen.GSer (v, v3, cs3)
                     end
               | NONE =>
                   let
                     val rctx = genRingCtx c
                     val s = PowerSeries.fromCoeffs rctx {valuation = valn, coeffs = cs}
                     val ds = PowerSeries.deriv rctx s
                     val v2 = PowerSeries.valuation ds
                     val rp = PowerSeries.relPrec ds
                     val (v3, cs3) = normalizeSerCoeffs (v2, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (ds, v2 + i)))
                   in
                     PariGen.GSer (v, v3, cs3)
                   end)
        | PariGen.GRFrac (v, num, den) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let
                       val dn = deriv c [num, PariGen.GStr vt]
                       val dd = deriv c [den, PariGen.GStr vt]
                       val top = gSub c (gMul c (dn, den), gMul c (num, dd))
                       val bot = gMul c (den, den)
                     in
                       if isZeroGen top then PariGen.GInt (IntInf.fromInt 0)
                       else gDiv c (top, bot)
                     end
                   else
                     let
                       val fctx = genFieldCtx c
                       val np = case num of PariGen.GPol (_, cs) => cs | _ => Vector.fromList [num]
                       val dp = case den of PariGen.GPol (_, cs) => cs | _ => Vector.fromList [den]
                       val rf = RatFunc.deriv fctx (RatFunc.make fctx (np, dp))
                     in
                       PariGen.GRFrac (v, PariGen.GPol (v, RatFunc.numerator rf), PariGen.GPol (v, RatFunc.denominator rf))
                     end
               | NONE =>
                   let
                     val fctx = genFieldCtx c
                     val np = case num of PariGen.GPol (_, cs) => cs | _ => Vector.fromList [num]
                     val dp = case den of PariGen.GPol (_, cs) => cs | _ => Vector.fromList [den]
                     val rf = RatFunc.deriv fctx (RatFunc.make fctx (np, dp))
                   in
                     PariGen.GRFrac (v, PariGen.GPol (v, RatFunc.numerator rf), PariGen.GPol (v, RatFunc.denominator rf))
                   end)
        | _ => PariGen.GInt (IntInf.fromInt 0)
    end

  fun derivn (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn, vOpt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, gv] => (a, b, SOME (optVarName "derivn" gv))
          | _ => argErr ("derivn", "expected (x, n) or (x, n, v)")
      val n = asSmallInt "derivn" gn
      fun step cur =
        case vOpt of
            NONE => deriv c [cur]
          | SOME vn => deriv c [cur, PariGen.GStr vn]
    in
      if n < 0 then MathError.raiseError (MathError.Domain, "PariPart1.derivn", "negative derivative order")
      else if n = 0 then gx
      else if isZeroGen gx then PariGen.GInt (IntInf.fromInt 0)
      else
        case gx of
            g as PariGen.GPol (v, _) =>
              if (case vOpt of NONE => true | SOME vt => vt = v) andalso isIntPolyGen g then
                intPolyToGen (v, IntPoly.derivN (#2 (genToIntPoly "derivn" g), n))
              else if (case vOpt of NONE => true | SOME vt => vt = v) andalso isRatPolyGen g then
                ratPolyToGen (v, RatPoly.derivN (#2 (genToRatPoly "derivn" g), n))
              else
                let
                  val _ = checkBudgetCount (#budget c, "PariPart1.derivn", n)
                  fun loop 0 cur = cur
                    | loop k cur = if isZeroGen cur then cur else loop (k - 1) (step cur)
                in
                  loop n gx
                end
          | _ =>
              let
                val _ = checkBudgetCount (#budget c, "PariPart1.derivn", n)
                fun loop 0 cur = cur
                  | loop k cur = if isZeroGen cur then cur else loop (k - 1) (step cur)
              in
                loop n gx
              end
    end

  fun intformal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, vOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gv] => (a, SOME (optVarName "intformal" gv))
          | _ => argErr ("intformal", "expected (x) or (x, v)")
      fun recInt x =
        case vOpt of
            NONE => intformal c [x]
          | SOME vn => intformal c [x, PariGen.GStr vn]
    in
      case gx of
          PariGen.GVec vec => PariGen.GVec (Vector.map recInt vec)
        | PariGen.GCol vec => PariGen.GCol (Vector.map recInt vec)
        | PariGen.GMat mat => PariGen.GMat (Vector.map (Vector.map recInt) mat)
        | PariGen.GPol (v, _) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     if isZeroGen gx then PariGen.GInt (IntInf.fromInt 0)
                     else PariGen.GPol (vt, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), gx])
                   else ratPolyToGen (v, RatPoly.intFormal (#2 (genToRatPoly "intformal" gx)))
               | NONE => ratPolyToGen (v, RatPoly.intFormal (#2 (genToRatPoly "intformal" gx))))
        | PariGen.GSer (v, valn, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     PariGen.GPol (vt, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), gx])
                   else
                     let
                       val fctx = genFieldCtx c
                       val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
                       val is0 = PowerSeries.intFormal fctx s
                       val v2 = PowerSeries.valuation is0
                       val rp = PowerSeries.relPrec is0
                       val (v3, cs3) = normalizeSerCoeffs (v2, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (is0, v2 + i)))
                     in
                       PariGen.GSer (v, v3, cs3)
                     end
               | NONE =>
                   let
                     val fctx = genFieldCtx c
                     val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
                     val is0 = PowerSeries.intFormal fctx s
                     val v2 = PowerSeries.valuation is0
                     val rp = PowerSeries.relPrec is0
                     val (v3, cs3) = normalizeSerCoeffs (v2, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (is0, v2 + i)))
                   in
                     PariGen.GSer (v, v3, cs3)
                   end)
        | _ =>
            let val v = Option.getOpt (vOpt, "x")
            in if isZeroGen gx then PariGen.GInt (IntInf.fromInt 0)
               else PariGen.GPol (v, Vector.fromList [PariGen.GInt (IntInf.fromInt 0), gx])
            end
    end

  fun sumformal (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = case xs of [a] => a | [a, _] => a | _ => argErr ("sumformal", "expected (x) or (x, v)")
      val (v, rp) = genToRatPoly "sumformal" gx
    in
      ratPolyToGen (v, RatPoly.sumFormal rp)
    end

  fun eval (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect2 "eval" xs of
        (g as PariGen.GPol (_, cs), pt) =>
          if isIntPolyGen g andalso (case pt of PariGen.GInt _ => true | _ => false) then
            PariGen.GInt (IntPoly.eval (#2 (genToIntPoly "eval" g), asInt "eval" pt))
          else if isRatPolyGen g andalso (Option.isSome (PariGen.toRatOpt pt)) then
            ratToGen (RatPoly.eval (#2 (genToRatPoly "eval" g), asRat "eval" pt))
          else PolyCtx.eval (genRingCtx c) (cs, pt)
      | (PariGen.GRFrac (_, num, den), pt) =>
          gDiv c (eval c [num, pt], eval c [den, pt])
      | (PariGen.GClosure f, arg) => f (c, asVecList "eval" arg)
      | (g, _) => g

  fun subst (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ge, vOpt, gr) =
        case xs of
            [a, b] => (a, NONE, b)
          | [a, PariGen.GPol (vn, _), b] => (a, SOME vn, b)
          | [a, PariGen.GStr vn, b] => (a, SOME vn, b)
          | _ => argErr ("subst", "expected (e, x) or (e, x, y)")
      fun recSubst x =
        case vOpt of
            NONE => subst c [x, gr]
          | SOME vn => subst c [x, PariGen.GStr vn, gr]
    in
      case ge of
          PariGen.GPol (v, cs) =>
            if (case vOpt of SOME vt => vt <> v | NONE => false) then
              trimPol (v, Vector.map recSubst cs)
            else
              (case gr of
                   PariGen.GPol (v2, _) =>
                     if isIntPolyGen ge andalso isIntPolyGen gr then
                       intPolyToGen (v2, IntPoly.subst (#2 (genToIntPoly "subst" ge), #2 (genToIntPoly "subst" gr)))
                     else if isRatPolyGen ge andalso isRatPolyGen gr then
                       ratPolyToGen (v2, RatPoly.subst (#2 (genToRatPoly "subst" ge), #2 (genToRatPoly "subst" gr)))
                     else
                       let
                         val n = Vector.length cs
                         fun horner i acc =
                           if i < 0 then acc
                           else horner (i - 1) (gAdd c (gMul c (acc, gr), Vector.sub (cs, i)))
                       in
                         horner (n - 1) (PariGen.GInt (IntInf.fromInt 0))
                       end
                 | _ => eval c [ge, gr])
        | PariGen.GRFrac (v, num, den) =>
            let val targetV = Option.getOpt (vOpt, v)
            in gDiv c (subst c [num, PariGen.GStr targetV, gr], subst c [den, PariGen.GStr targetV, gr]) end
        | PariGen.GVec vec => PariGen.GVec (Vector.map recSubst vec)
        | PariGen.GCol vec => PariGen.GCol (Vector.map recSubst vec)
        | PariGen.GMat mat => PariGen.GMat (Vector.map (Vector.map recSubst) mat)
        | _ => ge
    end

  fun substpol (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ge, gt, gy) = expect3 "substpol" xs
      val vOut =
        case gy of
            PariGen.GPol (vy, _) => vy
          | _ => polyVarName ge
    in
      if isIntPolyGen ge andalso isIntPolyGen gt andalso isIntPolyGen gy then
        let
          val (_, pe) = genToIntPoly "substpol" ge
          val (_, pt) = genToIntPoly "substpol" gt
          val (_, py) = genToIntPoly "substpol" gy
        in
          intPolyToGen (vOut, IntPoly.substPol (pe, pt, py))
        end
      else if isRatPolyGen ge andalso isRatPolyGen gt andalso isRatPolyGen gy then
        let
          val (_, pe) = genToRatPoly "substpol" ge
          val (_, pt) = genToRatPoly "substpol" gt
          val (_, py) = genToRatPoly "substpol" gy
          val _ =
            if RatPoly.degree pt <= 0 then
              MathError.raiseError (MathError.Domain, "PariPart1.substpol", "substituted polynomial must have degree >= 1")
            else ()
          fun loop (cur, pPow, acc) =
            if RatPoly.isZero cur then acc
            else
              let val (q, r) = RatPoly.divRem (cur, pt)
              in loop (q, RatPoly.mul (pPow, py), RatPoly.add (acc, RatPoly.mul (r, pPow))) end
        in
          ratPolyToGen (vOut, loop (pe, RatPoly.one, RatPoly.zero))
        end
      else argErr ("substpol", "expected integer or rational polynomials")
    end

  fun genToIntMPoly (oper : string) (spec : MPoly.ring_spec) (g : PariGen.gen) : IntInf.int MPoly.mpoly =
    let
      val vars = #vars spec
      fun varIdx name =
        let
          fun loop i =
            if i >= Vector.length vars then argErr (oper, "unknown variable: " ^ name)
            else if Vector.sub (vars, i) = name then i
            else loop (i + 1)
        in
          loop 0
        end
      fun conv (PariGen.GInt n) = MPoly.const RingCtx.intRingCtx (spec, n)
        | conv (PariGen.GPol (v, cs)) =
            let
              val idx = varIdx v
              val vx = MPoly.var RingCtx.intRingCtx (spec, idx)
              val n = Vector.length cs
              fun horner i acc =
                if i < 0 then acc
                else horner (i - 1) (MPoly.add RingCtx.intRingCtx
                  (MPoly.mul RingCtx.intRingCtx (acc, vx), conv (Vector.sub (cs, i))))
            in
              horner (n - 1) (MPoly.zero spec)
            end
        | conv _ = argErr (oper, "expected integer multivariate polynomial")
    in
      conv g
    end

  fun intMPolyToGen (spec : MPoly.ring_spec) (mp : IntInf.int MPoly.mpoly) : PariGen.gen =
    let
      val vars = #vars spec
      val terms = MPoly.toTerms mp
      fun termToGen (coeff, mono) =
        let
          val nv = Vector.length mono
          fun build i acc =
            if i >= nv then acc
            else
              let val e = Vector.sub (mono, i)
              in
                if e = 0 then build (i + 1) acc
                else
                  let
                    val vName = Vector.sub (vars, i)
                    val monoG = PariGen.GPol (vName, Vector.tabulate (e + 1, fn k =>
                      if k = e then PariGen.GInt (IntInf.fromInt 1) else PariGen.GInt (IntInf.fromInt 0)))
                  in
                    build (i + 1) (gMul PariGen.defaultCtx (acc, monoG))
                  end
              end
        in
          build 0 (PariGen.GInt coeff)
        end
    in
      List.foldl (fn (t, acc) => gAdd PariGen.defaultCtx (acc, termToGen t))
        (PariGen.GInt (IntInf.fromInt 0)) terms
    end

  fun collectVarNames (g : PariGen.gen) : string list =
    case variables PariGen.defaultCtx [g] of
        PariGen.GVec v => Vector.foldr (fn (PariGen.GPol (s, _), acc) => s :: acc | (_, acc) => acc) [] v
      | _ => []

  fun substvec (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ge, gvars, gvals) = expect3 "substvec" xs
      val vNames = List.map polyVarName (asVecList "substvec" gvars)
      val valList = asVecList "substvec" gvals
      val _ =
        if List.length vNames <> List.length valList then
          MathError.raiseError (MathError.DimensionMismatch, "PariPart1.substvec", "variable and value vector lengths differ")
        else ()
    in
      if List.null vNames then ge
      else
        let
          val allNames =
            let
              fun addUniq s acc = if List.exists (fn x => x = s) acc then acc else acc @ [s]
              val base = List.foldl (fn (s, acc) => addUniq s acc) vNames (collectVarNames ge)
            in
              List.foldl (fn (g, acc) => List.foldl (fn (s, a2) => addUniq s a2) acc (collectVarNames g)) base valList
            end
          val spec : MPoly.ring_spec = {vars = Vector.fromList allNames}
          val mp = genToIntMPoly "substvec" spec ge
          val idxs = Vector.tabulate (List.length vNames, fn i => i)
          val reps = Vector.fromList (List.map (genToIntMPoly "substvec" spec) valList)
        in
          intMPolyToGen spec (MPoly.substVec RingCtx.intRingCtx (mp, idxs, reps))
        end
    end

  fun diffop (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ge, gvars, gderivs, order) =
        case xs of
            [e, v, d] => (e, v, d, 1)
          | [e, v, d, gn] => (e, v, d, asSmallInt "diffop" gn)
          | _ => argErr ("diffop", "expected (expr, v, d) or (expr, v, d, n)")
      val vNames = List.map polyVarName (asVecList "diffop" gvars)
      val spec : MPoly.ring_spec = {vars = Vector.fromList vNames}
      val mp = genToIntMPoly "diffop" spec ge
      val derivs = Vector.fromList (List.map (genToIntMPoly "diffop" spec) (asVecList "diffop" gderivs))
    in
      intMPolyToGen spec (MPoly.diffOp RingCtx.intRingCtx {expr = mp, derivs = derivs, order = order})
    end

  fun polcoef (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn, vOpt) =
        case xs of
            [a, b] => (a, asSmallInt "polcoef" b, NONE)
          | [a, b, gv] => (a, asSmallInt "polcoef" b, SOME (optVarName "polcoef" gv))
          | _ => argErr ("polcoef", "expected (x, n) or (x, n, v)")
    in
      case gx of
          PariGen.GPol (v, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let
                       val mapped = trimPolyCoeffs (Vector.map (fn co =>
                         polcoef c [co, PariGen.GInt (IntInf.fromInt gn), PariGen.GStr vt]) cs)
                     in
                       if Vector.length mapped = 0 then PariGen.GInt (IntInf.fromInt 0)
                       else PariGen.GPol (v, mapped)
                     end
                   else if gn < 0 orelse gn >= Vector.length cs then PariGen.GInt (IntInf.fromInt 0)
                   else Vector.sub (cs, gn)
               | NONE =>
                   if gn < 0 orelse gn >= Vector.length cs then PariGen.GInt (IntInf.fromInt 0)
                   else Vector.sub (cs, gn))
        | PariGen.GSer (v, valn, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let
                       val (v2, cs2) = normalizeSerCoeffs (valn, Vector.map (fn co =>
                         polcoef c [co, PariGen.GInt (IntInf.fromInt gn), PariGen.GStr vt]) cs)
                     in
                       PariGen.GSer (v, v2, cs2)
                     end
                   else if gn < valn then PariGen.GInt (IntInf.fromInt 0)
                   else if gn - valn >= Vector.length cs then argErr ("polcoef", "precision exceeded in polcoef")
                   else Vector.sub (cs, gn - valn)
               | NONE =>
                   if gn < valn then PariGen.GInt (IntInf.fromInt 0)
                   else if gn - valn >= Vector.length cs then argErr ("polcoef", "precision exceeded in polcoef")
                   else Vector.sub (cs, gn - valn))
        | g => if gn = 0 then g else PariGen.GInt (IntInf.fromInt 0)
    end

  fun polcoeff (c : PariGen.ctx) (xs : args) : PariGen.gen = polcoef c xs

  fun poldegree (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, vOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gv] => (a, SOME (optVarName "poldegree" gv))
          | _ => argErr ("poldegree", "expected (x) or (x, v)")
      fun maxDegOpt (NONE, b) = b
        | maxDegOpt (a, NONE) = a
        | maxDegOpt (SOME a, SOME b) = SOME (Int.max (a, b))
      fun degInVar g vt =
        case poldegree c [g, PariGen.GStr vt] of
            PariGen.GInt k => SOME (IntInf.toInt k)
          | _ => NONE
    in
      case gx of
          PariGen.GPol (v, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let
                       val best = Vector.foldl (fn (co, acc) => maxDegOpt (acc, degInVar co vt)) NONE cs
                     in
                       case best of
                           NONE => PariGen.GInf ~1
                         | SOME d => PariGen.GInt (IntInf.fromInt d)
                     end
                   else
                     let val t = trimPolyCoeffs cs
                     in if Vector.length t = 0 then PariGen.GInf ~1
                        else PariGen.GInt (IntInf.fromInt (Vector.length t - 1))
                     end
               | NONE =>
                   let val t = trimPolyCoeffs cs
                   in if Vector.length t = 0 then PariGen.GInf ~1
                      else PariGen.GInt (IntInf.fromInt (Vector.length t - 1))
                   end)
        | PariGen.GSer (v, valn, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     let val best = Vector.foldl (fn (co, acc) => maxDegOpt (acc, degInVar co vt)) NONE cs
                     in case best of NONE => PariGen.GInf ~1 | SOME d => PariGen.GInt (IntInf.fromInt d) end
                   else
                     let val (v2, cs2) = normalizeSerCoeffs (valn, cs)
                     in if Vector.length cs2 = 0 then PariGen.GInf ~1
                        else PariGen.GInt (IntInf.fromInt (v2 + Vector.length cs2 - 1))
                     end
               | NONE =>
                   let val (v2, cs2) = normalizeSerCoeffs (valn, cs)
                   in if Vector.length cs2 = 0 then PariGen.GInf ~1
                      else PariGen.GInt (IntInf.fromInt (v2 + Vector.length cs2 - 1))
                   end)
        | PariGen.GRFrac (_, num, den) =>
            let
              val dn = case vOpt of NONE => poldegree c [num] | SOME vt => poldegree c [num, PariGen.GStr vt]
              val dd = case vOpt of NONE => poldegree c [den] | SOME vt => poldegree c [den, PariGen.GStr vt]
            in
              case (dn, dd) of
                  (PariGen.GInt a, PariGen.GInt b) => PariGen.GInt (IntInf.- (a, b))
                | _ => PariGen.GInf ~1
            end
        | _ =>
            if isZeroGen gx then PariGen.GInf ~1
            else PariGen.GInt (IntInf.fromInt 0)
    end

  fun pollead (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, vOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gv] => (a, SOME (optVarName "pollead" gv))
          | _ => argErr ("pollead", "expected (x) or (x, v)")
    in
      case gx of
          PariGen.GPol (v, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     (case poldegree c [gx, PariGen.GStr vt] of
                          PariGen.GInt d => polcoef c [gx, PariGen.GInt d, PariGen.GStr vt]
                        | _ => PariGen.GInt (IntInf.fromInt 0))
                   else
                     let val t = trimPolyCoeffs cs
                     in if Vector.length t = 0 then PariGen.GInt (IntInf.fromInt 0)
                        else Vector.sub (t, Vector.length t - 1)
                     end
               | NONE =>
                   let val t = trimPolyCoeffs cs
                   in if Vector.length t = 0 then PariGen.GInt (IntInf.fromInt 0)
                      else Vector.sub (t, Vector.length t - 1)
                   end)
        | PariGen.GSer (v, valn, cs) =>
            (case vOpt of
                 SOME vt =>
                   if vt <> v then
                     (case poldegree c [gx, PariGen.GStr vt] of
                          PariGen.GInt d => polcoef c [gx, PariGen.GInt d, PariGen.GStr vt]
                        | _ => PariGen.GInt (IntInf.fromInt 0))
                   else
                     let val (_, cs2) = normalizeSerCoeffs (valn, cs)
                     in if Vector.length cs2 = 0 then PariGen.GInt (IntInf.fromInt 0)
                        else Vector.sub (cs2, 0)
                     end
               | NONE =>
                   let val (_, cs2) = normalizeSerCoeffs (valn, cs)
                   in if Vector.length cs2 = 0 then PariGen.GInt (IntInf.fromInt 0)
                      else Vector.sub (cs2, 0)
                   end)
        | g => g
    end

  fun polresultant (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | [a, b, _, _] => (a, b)
          | _ => argErr ("polresultant", "expected (x, y)")
    in
      if isIntPolyGen ga andalso isIntPolyGen gb then
        PariGen.GInt (IntPoly.resultant (#2 (genToIntPoly "polresultant" ga),
                                         #2 (genToIntPoly "polresultant" gb)))
      else
        ratToGen (RatPoly.resultant (#2 (genToRatPoly "polresultant" ga),
                                     #2 (genToRatPoly "polresultant" gb)))
    end

  fun polresultantext (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | _ => argErr ("polresultantext", "expected (x, y)")
      val (v, pa) = genToIntPoly "polresultantext" ga
      val (_, pb) = genToIntPoly "polresultantext" gb
      val {res, u, v = vp} = IntPoly.resultantExt (pa, pb)
    in
      PariGen.GVec (Vector.fromList [intPolyToGen (v, u), intPolyToGen (v, vp), PariGen.GInt res])
    end

  fun bezoutres (c : PariGen.ctx) (xs : args) : PariGen.gen = polresultantext c xs

  fun poldisc (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = case xs of [a] => a | [a, _] => a | _ => argErr ("poldisc", "expected (P) or (P, v)")
    in
      if isIntPolyGen gx then PariGen.GInt (IntPoly.disc (#2 (genToIntPoly "poldisc" gx)))
      else ratToGen (RatPoly.disc (#2 (genToRatPoly "poldisc" gx)))
    end

  fun poldiscfactors (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, flag) =
        case xs of
            [a] => (a, false)
          | [a, gf] => (a, asBoolFlag "poldiscfactors" gf)
          | _ => argErr ("poldiscfactors", "expected (T) or (T, flag)")
      val (d, fac) = IntPoly.discFactors (#2 (genToIntPoly "poldiscfactors" gx), flag)
    in
      PariGen.GVec (Vector.fromList [PariGen.GInt d, facToGen fac])
    end

  fun poldiscreduced (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntPoly.discReduced (#2 (genToIntPoly "poldiscreduced" (expect1 "poldiscreduced" xs))))

  fun polsylvestermatrix (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "polsylvestermatrix" xs
    in
      if isIntPolyGen ga andalso isIntPolyGen gb then
        let
          val rows = IntPoly.sylvesterMatrix (#2 (genToIntPoly "polsylvestermatrix" ga),
                                              #2 (genToIntPoly "polsylvestermatrix" gb))
        in
          PariGen.GMat (Vector.map (Vector.map PariGen.GInt) rows)
        end
      else
        let
          val (_, pa) = genToRatPoly "polsylvestermatrix" ga
          val (_, pb) = genToRatPoly "polsylvestermatrix" gb
          val da = RatPoly.degree pa
          val db = RatPoly.degree pb
        in
          if da < 0 orelse db < 0 then
            MathError.raiseError (MathError.Domain, "PariPart1.polsylvestermatrix", "zero polynomial")
          else
            let
              val dim = da + db
              val rows = Vector.tabulate (dim, fn i =>
                if i < db then
                  Vector.tabulate (dim, fn j =>
                    let val idx = da - (j - i)
                    in if j >= i andalso idx >= 0 andalso idx <= da then ratToGen (RatPoly.coeff (pa, idx))
                       else PariGen.GInt (IntInf.fromInt 0)
                    end)
                else
                  let val r = i - db
                  in
                    Vector.tabulate (dim, fn j =>
                      let val idx = db - (j - r)
                      in if j >= r andalso idx >= 0 andalso idx <= db then ratToGen (RatPoly.coeff (pb, idx))
                         else PariGen.GInt (IntInf.fromInt 0)
                      end)
                  end)
            in
              PariGen.GMat rows
            end
        end
    end

  fun polsym (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn) = expect2 "polsym" xs
      val k = asSmallInt "polsym" gn
      val _ =
        if k < 0 then MathError.raiseError (MathError.Domain, "PariPart1.polsym", "k must be >= 0")
        else checkBudgetCount (#budget c, "PariPart1.polsym", k + 1)
    in
      if isIntPolyGen gx then
        let val (_, ip) = genToIntPoly "polsym" gx
        in
          if IntPoly.degree ip >= 0 andalso IntPoly.lead ip = IntInf.fromInt 1 then
            PariGen.GCol (Vector.map PariGen.GInt (IntPoly.newtonSym (ip, k)))
          else
            let
              val (_, rp) = genToRatPoly "polsym" gx
              val d = RatPoly.degree rp
              val _ = if d < 0 then MathError.raiseError (MathError.Domain, "PariPart1.polsym", "zero polynomial") else ()
              val lc = RatPoly.lead rp
              val a = Vector.tabulate (d + 1, fn j => Rational./ (RatPoly.coeff (rp, d - j), lc))
              val arr = Array.array (k + 1, Rational.zero)
              val () = Array.update (arr, 0, Rational.fromInt d)
              fun fill m =
                if m > k then ()
                else
                  let
                    val lim = Int.min (m - 1, d)
                    fun sumTerms j acc =
                      if j > lim then acc
                      else sumTerms (j + 1) (Rational.- (acc, Rational.* (Vector.sub (a, j), Array.sub (arr, m - j))))
                    val s0 = sumTerms 1 Rational.zero
                    val sm = if m <= d then Rational.- (s0, Rational.* (Rational.fromInt m, Vector.sub (a, m))) else s0
                  in
                    Array.update (arr, m, sm);
                    fill (m + 1)
                  end
              val () = fill 1
            in
              PariGen.GCol (Vector.tabulate (k + 1, fn i => ratToGen (Array.sub (arr, i))))
            end
        end
      else
        let
          val (_, rp) = genToRatPoly "polsym" gx
          val d = RatPoly.degree rp
          val _ = if d < 0 then MathError.raiseError (MathError.Domain, "PariPart1.polsym", "zero polynomial") else ()
          val lc = RatPoly.lead rp
          val a = Vector.tabulate (d + 1, fn j => Rational./ (RatPoly.coeff (rp, d - j), lc))
          val arr = Array.array (k + 1, Rational.zero)
          val () = Array.update (arr, 0, Rational.fromInt d)
          fun fill m =
            if m > k then ()
            else
              let
                val lim = Int.min (m - 1, d)
                fun sumTerms j acc =
                  if j > lim then acc
                  else sumTerms (j + 1) (Rational.- (acc, Rational.* (Vector.sub (a, j), Array.sub (arr, m - j))))
                val s0 = sumTerms 1 Rational.zero
                val sm = if m <= d then Rational.- (s0, Rational.* (Rational.fromInt m, Vector.sub (a, m))) else s0
              in
                Array.update (arr, m, sm);
                fill (m + 1)
              end
          val () = fill 1
        in
          PariGen.GCol (Vector.tabulate (k + 1, fn i => ratToGen (Array.sub (arr, i))))
        end
    end

  fun polrecip (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = expect1 "polrecip" xs
    in
      if isIntPolyGen gx then
        let val (v, ip) = genToIntPoly "polrecip" gx
        in intPolyToGen (v, IntPoly.recip ip) end
      else
        let
          val (v, rp) = genToRatPoly "polrecip" gx
          val cs = RatPoly.toCoeffs rp
          val n = Vector.length cs
        in
          ratPolyToGen (v, RatPoly.fromCoeffs (Vector.tabulate (n, fn i => Vector.sub (cs, n - 1 - i))))
        end
    end

  fun poltomonic (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = case xs of [a] => a | [a, _] => a | _ => argErr ("poltomonic", "expected (P) or (P, v)")
    in
      if isIntPolyGen gx then
        let val (v, ip) = genToIntPoly "poltomonic" gx
        in intPolyToGen (v, IntPoly.toMonic ip) end
      else
        let
          val (v, rp) = genToRatPoly "poltomonic" gx
          val (ip, _) = RatPoly.clearDenom rp
        in
          intPolyToGen (v, IntPoly.toMonic ip)
        end
    end

  fun polgraeffe (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = expect1 "polgraeffe" xs
    in
      if isIntPolyGen gx then
        let val (v, ip) = genToIntPoly "polgraeffe" gx
        in intPolyToGen (v, IntPoly.graeffe ip) end
      else
        let
          val (v, rp) = genToRatPoly "polgraeffe" gx
          val cs = RatPoly.toCoeffs rp
          val n = Vector.length cs
          val evenLen = (n + 1) div 2
          val oddLen = n div 2
          val gP = RatPoly.fromCoeffs (Vector.tabulate (evenLen, fn i => Vector.sub (cs, 2 * i)))
          val hP = RatPoly.fromCoeffs (Vector.tabulate (oddLen, fn i => Vector.sub (cs, 2 * i + 1)))
          val g2 = RatPoly.mul (gP, gP)
          val xh2 = RatPoly.mul (RatPoly.x, RatPoly.mul (hP, hP))
        in
          ratPolyToGen (v, RatPoly.sub (g2, xh2))
        end
    end

  fun polhensellift (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gpol, gfacs, gp, ga) =
        case xs of
            [a, b, c0, d] => (a, b, c0, d)
          | _ => argErr ("polhensellift", "expected (A, B, p, a)")
      val (v, poly) = genToIntPoly "polhensellift" gpol
      val facs = List.map (#2 o genToIntPoly "polhensellift") (asVecList "polhensellift" gfacs)
      val lifted = IntPoly.henselLift {poly = poly, factors = facs, prime = asInt "polhensellift" gp, liftExp = asSmallInt "polhensellift" ga}
    in
      PariGen.GVec (Vector.fromList (List.map (fn f => intPolyToGen (v, f)) lifted))
    end

  fun polfromroots (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gv, v) =
        case xs of
            [a] => (a, "x")
          | [a, PariGen.GStr vn] => (a, vn)
          | [a, PariGen.GPol (vn, _)] => (a, vn)
          | _ => argErr ("polfromroots", "expected (v) or (v, var)")
      val rs = List.map (asRat "polfromroots") (asVecList "polfromroots" gv)
    in
      ratPolyToGen (v, RatPoly.fromRoots rs)
    end

  fun polinterpolate (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gy, gptOpt) =
        case xs of
            [a] =>
              let val ys = asVec "polinterpolate" a
                  val xVec = Vector.tabulate (Vector.length ys, fn i => PariGen.GInt (IntInf.fromInt (i + 1)))
              in (PariGen.GVec xVec, a, NONE) end
          | [a, b] => (a, b, NONE)
          | [a, b, gpt] => (a, b, SOME gpt)
          | _ => argErr ("polinterpolate", "expected (X, Y) or (X, Y, x)")
      val xv = Vector.map (asRat "polinterpolate") (asVec "polinterpolate" gx)
      val yv = Vector.map (asRat "polinterpolate") (asVec "polinterpolate" gy)
      val rp = RatPoly.interpolate (xv, yv)
    in
      case gptOpt of
          NONE => ratPolyToGen ("x", rp)
        | SOME pt =>
            case PariGen.toRatOpt pt of
                SOME q => ratToGen (RatPoly.eval (rp, q))
              | NONE => eval c [ratPolyToGen ("x", rp), pt]
    end

  fun polisirreducible (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = expect1 "polisirreducible" xs
    in
      if isIntPolyGen gx then boolToGen (PolyFactor.isIrreducibleInt (#2 (genToIntPoly "polisirreducible" gx)))
      else if isRatPolyGen gx then boolToGen (PolyFactor.isIrreducibleRat (#2 (genToRatPoly "polisirreducible" gx)))
      else
        case gx of
            PariGen.GPol (_, cs) =>
              let
                fun findMod i =
                  if i >= Vector.length cs then NONE
                  else case Vector.sub (cs, i) of
                           PariGen.GIntMod (r, _) => SOME r
                         | _ => findMod (i + 1)
              in
                case findMod 0 of
                    SOME r =>
                      let
                        val p = Zn.modulus r
                        val fctx = case Zn.fieldCtxOpt r of SOME fc => fc | NONE => argErr ("polisirreducible", "modulus must be prime")
                        val ffCtx : Zn.elem RingCtx.finite_field_ctx = {
                          field = fctx, prime = p, degree = 1, order = p,
                          primRoot = Zn.ofInt (r, Option.getOpt (ZnStar.primRoot p, IntInf.fromInt 1)),
                          frobenius = fn (x, _) => x
                        }
                        val poly = Vector.map (fn PariGen.GIntMod (_, e) => e
                                                | PariGen.GInt k => Zn.ofInt (r, k)
                                                | _ => argErr ("polisirreducible", "bad mod coeff")) cs
                      in
                        boolToGen (PolyCtx.isIrreducibleFiniteField ffCtx poly)
                      end
                  | NONE => argErr ("polisirreducible", "unsupported polynomial coefficients")
              end
          | _ => argErr ("polisirreducible", "expected t_POL")
    end

  fun polroots (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = case xs of [a] => a | [a, _] => a | _ => argErr ("polroots", "expected (T)")
    in
      if isRatPolyGen gx then
        let
          val (_, rp) = genToRatPoly "polroots" gx
          val roots = PolyFactor.rootsComplex (#bitPrec c) rp
          val expanded = List.concat (List.map (fn (z, m) => List.tabulate (m, fn _ => cballToGen z)) roots)
        in
          PariGen.GCol (Vector.fromList expanded)
        end
      else
        case gx of
            PariGen.GPol (_, cs) =>
              let
                val cbVec = Vector.map (fn x => PariGen.toComplexBall (c, x)) cs
                val roots = PolyFactor.rootsComplexBall (#bitPrec c) cbVec
              in
                PariGen.GCol (Vector.fromList (List.map cballToGen roots))
              end
          | _ => argErr ("polroots", "expected t_POL")
    end

  fun polrootsbound (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = case xs of [a] => a | [a, _] => a | _ => argErr ("polrootsbound", "expected (T)")
      val (_, rp) = genToRatPoly "polrootsbound" gx
    in
      PariGen.GReal (PolyFactor.rootsBound (#bitPrec c) rp)
    end

  fun ratCauchyBound (rp : RatPoly.t) : Rational.t =
    let
      val d = RatPoly.degree rp
    in
      if d <= 0 then Rational.one
      else
        let
          val lc = Rational.abs (RatPoly.lead rp)
          fun loop i best =
            if i >= d then Rational.+ (Rational.one, best)
            else
              let val ratio = Rational./ (Rational.abs (RatPoly.coeff (rp, i)), lc)
              in loop (i + 1) (if Rational.> (ratio, best) then ratio else best) end
        in
          loop 0 Rational.zero
        end
    end

  datatype bound_ep = EpNegInf | EpPosInf | EpFin of Rational.t

  fun parseRealIntervalForPoly (oper : string, rp : RatPoly.t, ga : PariGen.gen, gb : PariGen.gen)
      : (Rational.t * Rational.t) option * bool =
    (* Returns (rangeOpt, emptyInterval). *)
    let
      fun classify g =
        case g of
            PariGen.GInf sgn => if sgn < 0 then EpNegInf else EpPosInf
          | PariGen.GInt n => EpFin (Rational.fromIntInf n)
          | PariGen.GFrac q => EpFin q
          | PariGen.GReal rb =>
              if RealBall.isFinite rb then
                (case BigFloat.toRational (RealBall.mid rb) of
                     SOME q => EpFin q
                   | NONE => argErr (oper, "non-finite real endpoint"))
              else if BigFloat.sign (RealBall.mid rb) >= 0 then EpPosInf
              else EpNegInf
          | _ => argErr (oper, "expected real or infinity interval endpoint")
      val bnd = ratCauchyBound rp
    in
      case (classify ga, classify gb) of
          (EpNegInf, EpPosInf) => (NONE, false)
        | (EpPosInf, _) => (NONE, true)
        | (_, EpNegInf) => (NONE, true)
        | (EpNegInf, EpFin b) =>
            let val lo = if Rational.< (Rational.~ bnd, b) then Rational.~ bnd else Rational.- (b, Rational.one)
            in (SOME (lo, b), false) end
        | (EpFin a, EpPosInf) =>
            let val hi = if Rational.> (bnd, a) then bnd else Rational.+ (a, Rational.one)
            in (SOME (a, hi), false) end
        | (EpFin a, EpFin b) => (SOME (a, b), Rational.> (a, b))
    end

  fun polrootsreal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, pairOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, PariGen.GVec v] =>
              if Vector.length v = 2 then (a, SOME (Vector.sub (v, 0), Vector.sub (v, 1)))
              else argErr ("polrootsreal", "expected [a, b] interval")
          | _ => argErr ("polrootsreal", "expected (T) or (T, [a, b])")
      val (_, rp) = genToRatPoly "polrootsreal" gp
      val (rangeOpt, emptyInt) =
        case pairOpt of
            NONE => (NONE, false)
          | SOME (ga, gb) => parseRealIntervalForPoly ("polrootsreal", rp, ga, gb)
    in
      if emptyInt then PariGen.GCol (Vector.fromList [])
      else
        let
          val roots = PolyFactor.rootsReal (#bitPrec c) (rp, rangeOpt)
          val expanded = List.concat (List.map (fn (r, m) => List.tabulate (m, fn _ => PariGen.GReal r)) roots)
        in
          PariGen.GCol (Vector.fromList expanded)
        end
    end

  fun polsturm (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, pairOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, PariGen.GVec v] =>
              if Vector.length v = 2 then (a, SOME (Vector.sub (v, 0), Vector.sub (v, 1)))
              else argErr ("polsturm", "expected [a, b] interval")
          | [a, ga, gb] => (a, SOME (ga, gb))
          | _ => argErr ("polsturm", "expected (T), (T, [a, b]), or (T, a, b)")
      val (_, rp) = genToRatPoly "polsturm" gp
      val (rangeOpt, emptyInt) =
        case pairOpt of
            NONE => (NONE, false)
          | SOME (ga, gb) => parseRealIntervalForPoly ("polsturm", rp, ga, gb)
      val count =
        if emptyInt then 0
        else
          case rangeOpt of
              NONE => PolyFactor.sturmCount (rp, NONE)
            | SOME (a, b) =>
                (case Rational.compare (a, b) of
                     GREATER => 0
                   | EQUAL =>
                       if Rational.isZero (RatPoly.eval (rp, a)) then 1 else 0
                   | LESS =>
                       let val base = PolyFactor.sturmCount (rp, SOME (a, b))
                       in if Rational.isZero (RatPoly.eval (rp, a)) then base + 1 else base end)
    in
      PariGen.GInt (IntInf.fromInt count)
    end

  fun polrootsmod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, p) =
        case xs of
            [a, b] => (a, asInt "polrootsmod" b)
          | [a as PariGen.GPol (_, cs)] =>
              (case findIntModPolyMod cs of
                   SOME pm => (a, pm)
                 | NONE => argErr ("polrootsmod", "expected (T, p)"))
          | _ => argErr ("polrootsmod", "expected (T, p)")
      val r = Zn.make p
      val _ =
        case Zn.fieldCtxOpt r of
            SOME _ => ()
          | NONE => MathError.raiseError (MathError.NotPrime, "PariPart1.polrootsmod", "p must be prime")
      val (_, zcs) = genToZnPoly "polrootsmod" (r, NONE, gp)
      val ip = IntPoly.fromCoeffs (Vector.map Zn.lift zcs)
      val rs = PolyCtx.rootsModPrime (p, ip)
    in
      PariGen.GCol (Vector.fromList (List.map (fn x => PariGen.GIntMod (r, Zn.ofInt (r, x))) rs))
    end

  fun polrootsff (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, pOpt, gf) =
        case xs of
            [a] => (a, NONE, NONE)
          | [a, b] => (a, NONE, SOME b)
          | [a, b, c0] => (a, SOME (asInt "polrootsff" b), SOME c0)
          | _ => argErr ("polrootsff", "expected (T) or (T, p, A)")
    in
      case gp of
          PariGen.GPol (_, cs) =>
            let
              fun findField i =
                if i >= Vector.length cs then NONE
                else case Vector.sub (cs, i) of
                         PariGen.GFfElt (f, _) => SOME f
                       | _ => findField (i + 1)
              val f =
                case (gf, pOpt, findField 0) of
                    (SOME (PariGen.GFfElt (f0, _)), _, _) => f0
                  | (SOME (PariGen.GPol (_, acs)), SOME p, _) =>
                      let
                        val r = Zn.make p
                        val (_, zcs) = genToZnPoly "polrootsff" (r, NONE, PariGen.GPol ("a", acs))
                      in
                        FiniteField.fromPoly (p, Vector.map Zn.lift zcs)
                      end
                  | (_, _, SOME f0) => f0
                  | _ => argErr ("polrootsff", "expected finite field polynomial")
              fun toElt (PariGen.GFfElt (f2, e)) =
                    if sameFiniteField (f, f2) then e
                    else MathError.raiseError (MathError.RingMismatch, "PariPart1.polrootsff", "incompatible finite field coefficients")
                | toElt (PariGen.GInt n) = FiniteField.ofInt (f, n)
                | toElt (PariGen.GIntMod (_, e)) = FiniteField.ofInt (f, Zn.lift e)
                | toElt _ = argErr ("polrootsff", "bad coeff")
              val rs = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx f) (Vector.map toElt cs)
            in
              PariGen.GCol (Vector.fromList (List.map (fn (e, _) => PariGen.GFfElt (f, e)) rs))
            end
        | _ => argErr ("polrootsff", "expected t_POL")
    end

  fun fft (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gw, gv) = expect2 "fft" xs
      val w = Vector.map (fn x => PariGen.toComplexBall (c, x)) (asVec "fft" gw)
      val v = Vector.map (fn x => PariGen.toComplexBall (c, x)) (asVec "fft" gv)
    in
      PariGen.GVec (Vector.map cballToGen (BallAnalysis.fft (#bitPrec c) (w, v)))
    end

  fun fftinv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gw, gv) = expect2 "fftinv" xs
      val w = Vector.map (fn x => PariGen.toComplexBall (c, x)) (asVec "fftinv" gw)
      val v = Vector.map (fn x => PariGen.toComplexBall (c, x)) (asVec "fftinv" gv)
    in
      PariGen.GVec (Vector.map cballToGen (BallAnalysis.fftInv (#bitPrec c) (w, v)))
    end

  fun extractVarAndIntArg (oper : string) (xs : args) : int * string =
    case xs of
        [gn] => (asSmallInt oper gn, "x")
      | [gn, PariGen.GPol (v, _)] => (asSmallInt oper gn, v)
      | [gn, PariGen.GStr v] => (asSmallInt oper gn, v)
      | _ => argErr (oper, "expected (n) or (n, var)")

  fun polchebyshev (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, kind, v) =
        case xs of
            [gn] => (asSmallInt "polchebyshev" gn, 1, "x")
          | [gn, gk] => (asSmallInt "polchebyshev" gn, asSmallInt "polchebyshev" gk, "x")
          | [gn, gk, PariGen.GPol (vn, _)] => (asSmallInt "polchebyshev" gn, asSmallInt "polchebyshev" gk, vn)
          | [gn, gk, PariGen.GStr vn] => (asSmallInt "polchebyshev" gn, asSmallInt "polchebyshev" gk, vn)
          | _ => argErr ("polchebyshev", "expected (n, [kind], [var])")
    in
      intPolyToGen (v, SpecialPoly.chebyshev (n, kind))
    end

  fun poltchebi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, v) = extractVarAndIntArg "poltchebi" xs
    in
      polchebyshev c [PariGen.GInt (IntInf.fromInt n), PariGen.GInt (IntInf.fromInt 1), PariGen.GStr v]
    end

  fun pollegendre (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (n, v) = extractVarAndIntArg "pollegendre" xs
    in ratPolyToGen (v, SpecialPoly.legendre n) end

  fun polhermite (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (n, v) = extractVarAndIntArg "polhermite" xs
    in intPolyToGen (v, SpecialPoly.hermite n) end

  fun pollaguerre (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, aOpt, v) =
        case xs of
            [gn] => (asSmallInt "pollaguerre" gn, NONE, "x")
          | [gn, ga] => (asSmallInt "pollaguerre" gn, SOME (asRat "pollaguerre" ga), "x")
          | [gn, ga, PariGen.GPol (vn, _)] => (asSmallInt "pollaguerre" gn, SOME (asRat "pollaguerre" ga), vn)
          | [gn, ga, PariGen.GStr vn] => (asSmallInt "pollaguerre" gn, SOME (asRat "pollaguerre" ga), vn)
          | _ => argErr ("pollaguerre", "expected (n, [alpha], [var])")
    in
      ratPolyToGen (v, SpecialPoly.laguerre (n, aOpt))
    end

  fun polcyclo (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (n, v) = extractVarAndIntArg "polcyclo" xs
    in intPolyToGen (v, SpecialPoly.cyclo n) end

  fun polcyclofactors (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = expect1 "polcyclofactors" xs
      val (v, ip) = genToIntPoly "polcyclofactors" gx
    in
      PariGen.GVec (Vector.fromList (List.map (fn p => intPolyToGen (v, p)) (SpecialPoly.cycloFactors ip)))
    end

  fun poliscyclo (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (_, ip) = genToIntPoly "poliscyclo" (expect1 "poliscyclo" xs)
    in case SpecialPoly.isCyclo ip of SOME n => PariGen.GInt (IntInf.fromInt n) | NONE => PariGen.GInt (IntInf.fromInt 0) end

  fun poliscycloprod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (_, ip) = genToIntPoly "poliscycloprod" (expect1 "poliscycloprod" xs)
    in boolToGen (SpecialPoly.isCycloProd ip) end

  fun polsubcyclo (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gd, v) =
        case xs of
            [a, b] => (a, b, "x")
          | [a, b, PariGen.GPol (vn, _)] => (a, b, vn)
          | [a, b, PariGen.GStr vn] => (a, b, vn)
          | _ => argErr ("polsubcyclo", "expected (n, d, [v])")
      val ps = SpecialPoly.subcyclo (asInt "polsubcyclo" gn, asSmallInt "polsubcyclo" gd)
    in
      case ps of
          [p] => intPolyToGen (v, p)
        | _ => PariGen.GVec (Vector.fromList (List.map (fn p => intPolyToGen (v, p)) ps))
    end

  fun polsubcyclofast (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gd, v) =
        case xs of
            [a, b] => (a, b, "x")
          | [a, b, PariGen.GPol (vn, _)] => (a, b, vn)
          | [a, b, PariGen.GStr vn] => (a, b, vn)
          | _ => argErr ("polsubcyclofast", "expected (p, d, [v])")
    in
      intPolyToGen (v, SpecialPoly.subcycloFast (asInt "polsubcyclofast" gp, asSmallInt "polsubcyclofast" gd))
    end

  fun polzagier (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gn, gm) = expect2 "polzagier" xs
    in ratPolyToGen ("x", SpecialPoly.zagier (asSmallInt "polzagier" gn, asSmallInt "polzagier" gm)) end

  fun modInvFromCode (k : int) : SpecialPoly.modular_inv =
    if k = 0 then SpecialPoly.InvJ
    else if k = 1 then SpecialPoly.InvWeberF
    else SpecialPoly.InvCode k

  fun polclass (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gd, inv, v) =
        case xs of
            [d] => (d, SpecialPoly.InvJ, "x")
          | [d, gi] => (d, modInvFromCode (asSmallInt "polclass" gi), "x")
          | [d, gi, PariGen.GPol (vn, _)] => (d, modInvFromCode (asSmallInt "polclass" gi), vn)
          | [d, gi, PariGen.GStr vn] => (d, modInvFromCode (asSmallInt "polclass" gi), vn)
          | _ => argErr ("polclass", "expected (D, [inv], [var])")
    in
      intPolyToGen (v, SpecialPoly.hilbertClassPoly {disc = asInt "polclass" gd, inv = inv})
    end

  fun polisclass (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, dOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gd] => (a, SOME (asInt "polisclass" gd))
          | _ => argErr ("polisclass", "expected (P) or (P, D)")
      val (_, ip) = genToIntPoly "polisclass" gp
    in
      case SpecialPoly.isClassPoly (ip, dOpt) of
          SOME (d, _) => PariGen.GInt d
        | NONE => PariGen.GInt (IntInf.fromInt 0)
    end

  fun polmodular (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, inv, vx, vy) =
        case xs of
            [l] => (l, SpecialPoly.InvJ, "x", "y")
          | [l, gi] => (l, modInvFromCode (asSmallInt "polmodular" gi), "x", "y")
          | [l, gi, PariGen.GPol (v1, _), PariGen.GPol (v2, _)] => (l, modInvFromCode (asSmallInt "polmodular" gi), v1, v2)
          | [l, gi, PariGen.GStr v1, PariGen.GStr v2] => (l, modInvFromCode (asSmallInt "polmodular" gi), v1, v2)
          | _ => argErr ("polmodular", "expected (L, [inv], [vx, vy])")
      val rows = SpecialPoly.modularPoly {
        level = asSmallInt "polmodular" gl,
        inv = inv,
        seadataHook = SOME (MathTables.seaHook (#dataCfg c))
      }
    in
      PariGen.GPol (vx, Vector.map (fn p => intPolyToGen (vy, p)) rows)
    end

  fun serreverse (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "serreverse" xs of
        PariGen.GSer (v, valn, cs) =>
          let
            val fctx = genFieldCtx c
            val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
            val rev = PowerSeries.reverse fctx s
            val rv = PowerSeries.valuation rev
            val rp = PowerSeries.relPrec rev
          in
            PariGen.GSer (v, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (rev, rv + i)))
          end
      | _ => argErr ("serreverse", "expected t_SER")

  fun serconvol (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect2 "serconvol" xs of
        (PariGen.GSer (v1, val1, cs1), PariGen.GSer (v2, val2, cs2)) =>
          if v1 <> v2 then
            MathError.raiseError (MathError.RingMismatch, "PariPart1.serconvol", "power series variables must match")
          else
            let
              val rctx = genRingCtx c
              val s1 = PowerSeries.fromCoeffs rctx {valuation = val1, coeffs = cs1}
              val s2 = PowerSeries.fromCoeffs rctx {valuation = val2, coeffs = cs2}
              val res = PowerSeries.convol rctx (s1, s2)
              val rv = PowerSeries.valuation res
              val rp = PowerSeries.relPrec res
              val (v3, cs3) = normalizeSerCoeffs (rv, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (res, rv + i)))
            in
              PariGen.GSer (v1, v3, cs3)
            end
      | _ => argErr ("serconvol", "expected two t_SER")

  fun serlaplace (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "serlaplace" xs of
        PariGen.GSer (v, valn, cs) =>
          let
            val rctx = genRingCtx c
            val s = PowerSeries.fromCoeffs rctx {valuation = valn, coeffs = cs}
            val res = PowerSeries.laplace rctx s
            val rv = PowerSeries.valuation res
            val rp = PowerSeries.relPrec res
          in
            PariGen.GSer (v, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff rctx (res, rv + i)))
          end
      | _ => argErr ("serlaplace", "expected t_SER")

  fun seralgdep (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, gd, gr) =
        case xs of
            [s, d, r] => (s, asSmallInt "seralgdep" d, asSmallInt "seralgdep" r)
          | _ => argErr ("seralgdep", "expected (s, ydeg, xdeg)")
    in
      case gs of
          PariGen.GSer (_, valn, cs) =>
            let
              val fctx = genFieldCtx c
              val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
            in
              case PowerSeries.algDep fctx {series = s, polyDeg = gd, coeffDeg = gr} of
                  SOME polys =>
                    PariGen.GPol ("y", Vector.map (fn p => PariGen.GPol ("x", p)) polys)
                | NONE => PariGen.GInt (IntInf.fromInt 0)
            end
        | _ => argErr ("seralgdep", "expected t_SER")
    end

  fun serdiffdep (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, gd, gr) =
        case xs of
            [s, d, r] => (s, asSmallInt "serdiffdep" d, asSmallInt "serdiffdep" r)
          | _ => argErr ("serdiffdep", "expected (s, order, xdeg)")
    in
      case gs of
          PariGen.GSer (_, valn, cs) =>
            let
              val fctx = genFieldCtx c
              val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
            in
              case PowerSeries.diffDep fctx {series = s, order = gd, coeffDeg = gr} of
                  SOME polys =>
                    PariGen.GVec (Vector.map (fn p => PariGen.GPol ("x", p)) polys)
                | NONE => PariGen.GInt (IntInf.fromInt 0)
            end
        | _ => argErr ("serdiffdep", "expected t_SER")
    end

  fun taylor (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, v, d) =
        case xs of
            [f, PariGen.GPol (vn, _)] => (f, vn, #seriesPrec c)
          | [f, PariGen.GStr vn] => (f, vn, #seriesPrec c)
          | [f, PariGen.GPol (vn, _), gd] => (f, vn, asSmallInt "taylor" gd)
          | [f, PariGen.GStr vn, gd] => (f, vn, asSmallInt "taylor" gd)
          | [f] => (f, polyVarName f, #seriesPrec c)
          | _ => argErr ("taylor", "expected (f, x, [d])")
    in
      Ser c [gf, PariGen.GStr v, PariGen.GInt (IntInf.fromInt d)]
    end

  (* ---- p-adic numbers & polynomials ---- *)

  fun asPadic (oper : string) (g : PariGen.gen) : Padic.field * Padic.t =
    case g of
        PariGen.GPadic p => p
      | _ => argErr (oper, "expected t_PADIC")

  fun newtonpoly (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gp0) = expect2 "newtonpoly" xs
      val (_, ip) = genToIntPoly "newtonpoly" gp
      val slopes = PadicPoly.newtonPoly (ip, asInt "newtonpoly" gp0)
    in
      PariGen.GVec (Vector.fromList (List.map ratToGen slopes))
    end

  fun teichmuller (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gpOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, b] => (a, SOME b)
          | _ => argErr ("teichmuller", "expected (x) or (x, tab)")
      val _ = gpOpt
      val (f, x) = asPadic "teichmuller" gx
    in
      PariGen.GPadic (f, Padic.teichmuller (f, x))
    end

  fun padicappr (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, ga) = expect2 "padicappr" xs
      val (_, ip) = genToIntPoly "padicappr" gp
      val (f, a) = asPadic "padicappr" ga
      val v = Padic.valuation a
    in
      if v < 0 then
        MathError.raiseError (MathError.Domain, "PariPart1.padicappr", "negative p-adic valuation")
      else
        let
          val p = Padic.prime f
          val absP = Int.max (1, v + Padic.relPrec a)
          val seed =
            if v > 0 orelse Padic.isZero a then Padic.zero (f, 1)
            else
              let val aLift = Rational.num (Padic.lift (f, a))
              in Padic.fromInt (f, IntInf.mod (aLift, p), 1) end
          val roots = PadicPoly.padicAppr (f, ip, seed, absP)
        in
          PariGen.GCol (Vector.fromList (List.map (fn r => PariGen.GPadic (f, r)) roots))
        end
    end

  fun polrootspadic (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gp0, gr) = expect3 "polrootspadic" xs
      val (_, ip) = genToIntPoly "polrootspadic" gp
      val f = Padic.makeField (asInt "polrootspadic" gp0)
      val pr = asSmallInt "polrootspadic" gr
      val roots = PadicPoly.rootsPadic (f, ip, pr)
    in
      PariGen.GCol (Vector.fromList (List.map (fn r => PariGen.GPadic (f, r)) roots))
    end

  fun factorpadic (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gp0, gr) =
        case xs of
            [a, b, c0] => (a, b, c0)
          | [a, b, c0, _] => (a, b, c0)
          | _ => argErr ("factorpadic", "expected (pol, p, r)")
      val (v, ip) = genToIntPoly "factorpadic" gp
      val f = Padic.makeField (asInt "factorpadic" gp0)
      val pr = asSmallInt "factorpadic" gr
      val facs = PadicPoly.factorPadic (f, ip, pr)
      val rows = List.map (fn (poly, e) =>
        Vector.fromList [PariGen.GPol (v, Vector.map (fn x => PariGen.GPadic (f, x)) poly),
                         PariGen.GInt (IntInf.fromInt e)]) facs
    in
      PariGen.GMat (Vector.fromList rows)
    end

  fun polteichmuller (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gd, gr) = expect3 "polteichmuller" xs
    in
      intPolyToGen ("x", PadicPoly.polTeichmuller (asInt "polteichmuller" gp,
                                                   asSmallInt "polteichmuller" gd,
                                                   asSmallInt "polteichmuller" gr))
    end

  fun padicfields (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gp, gd, flag) =
        case xs of
            [a, b] => (a, b, false)
          | [a, b, gf] => (a, b, asBoolFlag "padicfields" gf)
          | _ => argErr ("padicfields", "expected (p, d) or (p, d, flag)")
      val exts = PadicPoly.padicFields (asInt "padicfields" gp, asSmallInt "padicfields" gd, flag)
      fun extToGen (e : PadicPoly.local_ext) : PariGen.gen =
        if flag then intPolyToGen ("x", #definingPoly e)
        else PariGen.GVec (Vector.fromList [
               intPolyToGen ("x", #definingPoly e),
               PariGen.GInt (IntInf.fromInt (#ramIndex e)),
               PariGen.GInt (IntInf.fromInt (#inertiaDeg e)),
               PariGen.GInt (IntInf.fromInt (#discVal e)),
               PariGen.GInt (IntInf.fromInt (#numAuto e))
             ])
    in
      PariGen.GVec (Vector.fromList (List.map extToGen exts))
    end

  (* ---- Linear algebra, Lattices, and Quadratic forms (90 functions) ---- *)

  fun matid (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    intMatToGen (IntMat.identity (asSmallInt "matid" (expect1 "matid" xs)))

  fun matdiagonal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val v = asVec "matdiagonal" (expect1 "matdiagonal" xs)
      val n = Vector.length v
      val _ = MathBudget.checkMatrixDim (#budget c, "PariPart1.matdiagonal", n, n)
    in
      PariGen.GMat (Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if i = j then Vector.sub (v, i) else PariGen.GInt (IntInf.fromInt 0))))
    end

  fun matisdiagonal (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm = expect1 "matisdiagonal" xs
    in
      case gm of
          PariGen.GMat m =>
            let
              val (nr, nc) = matDims ("matisdiagonal", m)
              val ok =
                if nr <> nc then false
                else if nr = 0 then true
                else
                  let
                    fun checkR i =
                      if i >= nr then true
                      else
                        let
                          val row = Vector.sub (m, i)
                          fun checkC j =
                            if j >= nc then true
                            else if i <> j andalso not (isZeroGen (Vector.sub (row, j))) then false
                            else checkC (j + 1)
                        in
                          checkC 0 andalso checkR (i + 1)
                        end
                  in
                    checkR 0
                  end
            in
              boolToGen ok
            end
        | _ => argErr ("matisdiagonal", "expected t_MAT")
    end

  fun matsize (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "matsize" xs of
        PariGen.GMat m =>
          let
            val nr = Vector.length m
            val nc = if nr = 0 then 0 else Vector.length (Vector.sub (m, 0))
          in
            PariGen.GVec (Vector.fromList [PariGen.GInt (IntInf.fromInt nr), PariGen.GInt (IntInf.fromInt nc)])
          end
      | PariGen.GVec v =>
          PariGen.GVec (Vector.fromList [PariGen.GInt (IntInf.fromInt 1), PariGen.GInt (IntInf.fromInt (Vector.length v))])
      | PariGen.GCol v =>
          PariGen.GVec (Vector.fromList [PariGen.GInt (IntInf.fromInt (Vector.length v)), PariGen.GInt (IntInf.fromInt 1)])
      | _ => argErr ("matsize", "expected t_MAT, t_VEC, or t_COL")

  fun mattranspose (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "mattranspose" xs of
        PariGen.GVec v => PariGen.GCol v
      | PariGen.GCol v => PariGen.GVec v
      | PariGen.GMat m => PariGen.GMat (MatCtx.transpose m)
      | _ => argErr ("mattranspose", "expected t_MAT, t_VEC, or t_COL")

  fun matpascal (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, qOpt) =
        case xs of
            [gn] => (asSmallInt "matpascal" gn, NONE)
          | [gn, gq] => (asSmallInt "matpascal" gn, SOME (asInt "matpascal" gq))
          | _ => argErr ("matpascal", "expected (n) or (n, q)")
    in
      intMatToGen (IntMat.pascal (n, qOpt))
    end

  fun mathilbert (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    ratMatToGen (RatMat.hilbert (asSmallInt "mathilbert" (expect1 "mathilbert" xs)))

  fun matcompanion (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gp = expect1 "matcompanion" xs
    in
      if isIntPolyGen gp then
        let val (_, ip) = genToIntPoly "matcompanion" gp
        in
          if IntPoly.degree ip < 0 then
            MathError.raiseError (MathError.Domain, "PariPart1.matcompanion", "zero polynomial")
          else if IntPoly.degree ip = 0 then
            PariGen.GMat (Vector.fromList [])
          else if IntPoly.lead ip = IntInf.fromInt 1 then
            intMatToGen (IntMat.companion ip)
          else
            let
              val (_, rp) = genToRatPoly "matcompanion" gp
              val d = RatPoly.degree rp
              val lc = RatPoly.lead rp
            in
              ratMatToGen (RatMat.fromRows (Vector.tabulate (d, fn i =>
                Vector.tabulate (d, fn j =>
                  if j = d - 1 then Rational.~ (Rational./ (RatPoly.coeff (rp, i), lc))
                  else if i = j + 1 then Rational.one
                  else Rational.zero))))
            end
        end
      else
        let
          val (_, rp) = genToRatPoly "matcompanion" gp
          val d = RatPoly.degree rp
        in
          if d < 0 then MathError.raiseError (MathError.Domain, "PariPart1.matcompanion", "zero polynomial")
          else if d = 0 then PariGen.GMat (Vector.fromList [])
          else
            let val lc = RatPoly.lead rp
            in
              ratMatToGen (RatMat.fromRows (Vector.tabulate (d, fn i =>
                Vector.tabulate (d, fn j =>
                  if j = d - 1 then Rational.~ (Rational./ (RatPoly.coeff (rp, i), lc))
                  else if i = j + 1 then Rational.one
                  else Rational.zero))))
            end
        end
    end

  fun concat (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      fun concat2 (a, b) =
        case (a, b) of
            (PariGen.GStr s1, PariGen.GStr s2) => PariGen.GStr (s1 ^ s2)
          | (PariGen.GVec v1, PariGen.GVec v2) =>
              PariGen.GVec (Vector.concat [v1, v2])
          | (PariGen.GVec v1, PariGen.GMat m2) =>
              let val (nr2, nc2) = matDims ("concat", m2)
              in
                if nr2 = 0 then PariGen.GMat (Vector.fromList [v1])
                else if Vector.length v1 <> nc2 then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.concat", "row length mismatch")
                else PariGen.GMat (Vector.concat [Vector.fromList [v1], m2])
              end
          | (PariGen.GMat m1, PariGen.GVec v2) =>
              let val (nr1, nc1) = matDims ("concat", m1)
              in
                if nr1 = 0 then PariGen.GMat (Vector.fromList [v2])
                else if Vector.length v2 <> nc1 then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.concat", "row length mismatch")
                else PariGen.GMat (Vector.concat [m1, Vector.fromList [v2]])
              end
          | (PariGen.GMat m1, PariGen.GCol c2) =>
              let val (nr1, _) = matDims ("concat", m1)
              in
                if nr1 = 0 then PariGen.GMat (Vector.map (fn x => Vector.fromList [x]) c2)
                else if Vector.length c2 <> nr1 then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.concat", "column length mismatch")
                else PariGen.GMat (Vector.tabulate (nr1, fn i =>
                  Vector.concat [Vector.sub (m1, i), Vector.fromList [Vector.sub (c2, i)]]))
              end
          | (PariGen.GCol c1, PariGen.GMat m2) =>
              let val (nr2, _) = matDims ("concat", m2)
              in
                if nr2 = 0 then PariGen.GMat (Vector.map (fn x => Vector.fromList [x]) c1)
                else if Vector.length c1 <> nr2 then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.concat", "column length mismatch")
                else PariGen.GMat (Vector.tabulate (nr2, fn i =>
                  Vector.concat [Vector.fromList [Vector.sub (c1, i)], Vector.sub (m2, i)]))
              end
          | (PariGen.GVec v1, x) =>
              PariGen.GVec (Vector.concat [v1, Vector.fromList [x]])
          | (x, PariGen.GVec v2) =>
              PariGen.GVec (Vector.concat [Vector.fromList [x], v2])
          | (PariGen.GCol v1, PariGen.GCol v2) =>
              PariGen.GCol (Vector.concat [v1, v2])
          | (PariGen.GCol v1, x) =>
              PariGen.GCol (Vector.concat [v1, Vector.fromList [x]])
          | (x, PariGen.GCol v2) =>
              PariGen.GCol (Vector.concat [Vector.fromList [x], v2])
          | (PariGen.GVecSmall v1, PariGen.GVecSmall v2) =>
              PariGen.GVecSmall (Vector.concat [v1, v2])
          | (PariGen.GMat m1, PariGen.GMat m2) =>
              let
                val (nr1, _) = matDims ("concat", m1)
                val (nr2, _) = matDims ("concat", m2)
              in
                if nr1 = 0 then PariGen.GMat m2
                else if nr2 = 0 then PariGen.GMat m1
                else if nr1 <> nr2 then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.concat", "matrix row count mismatch")
                else PariGen.GMat (Vector.tabulate (nr1, fn i =>
                  Vector.concat [Vector.sub (m1, i), Vector.sub (m2, i)]))
              end
          | _ => PariGen.GVec (Vector.fromList [a, b])
      fun concatMany (elems : PariGen.gen list) : PariGen.gen =
        case elems of
            [] => PariGen.GVec (Vector.fromList [])
          | [x] => x
          | h :: t =>
              if List.all (fn PariGen.GStr _ => true | _ => false) elems then
                PariGen.GStr (String.concat (List.map (fn PariGen.GStr s => s | _ => "") elems))
              else if List.all (fn PariGen.GVec _ => true | _ => false) elems then
                PariGen.GVec (Vector.concat (List.map (fn PariGen.GVec v => v | _ => Vector.fromList []) elems))
              else if List.all (fn PariGen.GCol _ => true | _ => false) elems then
                PariGen.GCol (Vector.concat (List.map (fn PariGen.GCol v => v | _ => Vector.fromList []) elems))
              else if List.all (fn PariGen.GVecSmall _ => true | _ => false) elems then
                PariGen.GVecSmall (Vector.concat (List.map (fn PariGen.GVecSmall v => v | _ => Vector.fromList []) elems))
              else
                List.foldl (fn (x, acc) => concat2 (acc, x)) h t
    in
      case xs of
          [PariGen.GVec v] => concatMany (Vector.foldr op :: [] v)
        | [PariGen.GCol v] => concatMany (Vector.foldr op :: [] v)
        | [PariGen.GList l] => concatMany l
        | [a, b] => concat2 (a, b)
        | _ => argErr ("concat", "expected (x, y) or (v)")
    end

  fun matconcat (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm = expect1 "matconcat" xs
      val blockGrid =
        case gm of
            PariGen.GMat m =>
              let val _ = matDims ("matconcat", m) in m end
          | PariGen.GVec v => Vector.fromList [v]
          | PariGen.GCol v => Vector.map (fn x => Vector.fromList [x]) v
          | _ => argErr ("matconcat", "expected block matrix or vector")
      fun toMatBlock (PariGen.GMat m) =
            let val _ = matDims ("matconcat", m) in m end
        | toMatBlock (PariGen.GVec v) = Vector.fromList [v]
        | toMatBlock (PariGen.GCol v) = Vector.map (fn x => Vector.fromList [x]) v
        | toMatBlock x = Vector.fromList [Vector.fromList [x]]
      val nrB = Vector.length blockGrid
      fun buildBlockRow rIdx =
        let
          val rowBlocks = Vector.sub (blockGrid, rIdx)
          val ncB = Vector.length rowBlocks
          val mats = Vector.tabulate (ncB, fn cIdx => toMatBlock (Vector.sub (rowBlocks, cIdx)))
          val subRows = if ncB = 0 then 0 else Vector.length (Vector.sub (mats, 0))
          val () = Vector.app (fn bm =>
            if Vector.length bm <> subRows then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.matconcat", "block row height mismatch")
            else ()) mats
        in
          Vector.tabulate (subRows, fn i =>
            Vector.concat (List.tabulate (ncB, fn cIdx => Vector.sub (Vector.sub (mats, cIdx), i))))
        end
      val res = Vector.concat (List.tabulate (nrB, buildBlockRow))
      val _ = matDims ("matconcat", res)
    in
      PariGen.GMat res
    end

  fun matmuldiagonal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, gd) = expect2 "matmuldiagonal" xs
      val dv = asVec "matmuldiagonal" gd
    in
      if isIntMatGen gm andalso Vector.foldl (fn (PariGen.GInt _, ok) => ok | (_, _) => false) true dv then
        let
          val m = genToIntMat "matmuldiagonal" gm
          val d = Vector.map (asInt "matmuldiagonal") dv
        in
          intMatToGen (IntMat.mulDiag (m, d))
        end
      else
        case gm of
            PariGen.GMat m =>
              let
                val (nr, nc) = matDims ("matmuldiagonal", m)
              in
                if nc <> Vector.length dv then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.matmuldiagonal", "diagonal vector length mismatch")
                else
                  PariGen.GMat (Vector.tabulate (nr, fn i =>
                    let val row = Vector.sub (m, i)
                    in Vector.tabulate (nc, fn j => gMul c (Vector.sub (row, j), Vector.sub (dv, j))) end))
              end
          | _ => argErr ("matmuldiagonal", "expected (M, d)")
    end

  fun matmultodiagonal (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "matmultodiagonal" xs
      fun diagMat (diag : PariGen.gen vector) : PariGen.gen =
        let val n = Vector.length diag
        in
          PariGen.GMat (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j =>
              if i = j then Vector.sub (diag, i) else PariGen.GInt (IntInf.fromInt 0))))
        end
    in
      if isIntMatGen ga andalso isIntMatGen gb then
        let
          val a = genToIntMat "matmultodiagonal" ga
          val b = genToIntMat "matmultodiagonal" gb
        in
          diagMat (Vector.map PariGen.GInt (IntMat.mulToDiag (a, b)))
        end
      else
        case (ga, gb) of
            (PariGen.GMat ma, PariGen.GMat mb) =>
              let
                val (nrA, ncA) = matDims ("matmultodiagonal", ma)
                val (nrB, ncB) = matDims ("matmultodiagonal", mb)
              in
                if ncA <> nrB orelse nrA <> ncB then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.matmultodiagonal", "matrix dimensions incompatible")
                else
                  let
                    val diag = Vector.tabulate (nrA, fn i =>
                      let
                        val rowA = Vector.sub (ma, i)
                        fun dot k acc =
                          if k >= ncA then acc
                          else dot (k + 1) (gAdd c (acc, gMul c (Vector.sub (rowA, k), Vector.sub (Vector.sub (mb, k), i))))
                      in
                        dot 0 (PariGen.GInt (IntInf.fromInt 0))
                      end)
                  in
                    diagMat diag
                  end
              end
          | _ => argErr ("matmultodiagonal", "expected two t_MAT")
    end

  fun trace (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "trace" xs of
        g as PariGen.GMat m =>
          let
            val (nr, nc) = matDims ("trace", m)
          in
            if nr <> nc then
              MathError.raiseError (MathError.DimensionMismatch, "PariPart1.trace", "matrix must be square")
            else if isIntMatGen g then PariGen.GInt (IntMat.trace (genToIntMat "trace" g))
            else
              let
                fun sumDiag i acc =
                  if i >= nr then acc
                  else sumDiag (i + 1) (gAdd c (acc, Vector.sub (Vector.sub (m, i), i)))
              in
                sumDiag 0 (PariGen.GInt (IntInf.fromInt 0))
              end
          end
      | PariGen.GComplex z =>
          PariGen.GReal (RealBall.mul2Exp (ComplexBall.re z, IntInf.fromInt 1))
      | PariGen.GInt n => PariGen.GInt (IntInf.* (n, IntInf.fromInt 2))
      | PariGen.GFrac q => ratToGen (Rational.* (q, Rational.fromInt 2))
      | PariGen.GReal x => PariGen.GReal (RealBall.mul2Exp (x, IntInf.fromInt 1))
      | _ => argErr ("trace", "expected matrix or scalar")

  fun matdet (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm = case xs of [a] => a | [a, _] => a | _ => argErr ("matdet", "expected (x) or (x, flag)")
    in
      if isIntMatGen gm then PariGen.GInt (IntMat.det (genToIntMat "matdet" gm))
      else if isRatMatGen gm then ratToGen (RatMat.det (genToRatMat "matdet" gm))
      else
        case gm of
            PariGen.GMat m =>
              if Vector.foldl (fn (r, ok) => ok andalso Vector.foldl (fn (x, ok2) => ok2 andalso isNumericReal x) true r) true m then
                PariGen.GReal (BallLinAlg.realDet (#bitPrec c) (genToRealMat c "matdet" gm))
              else MatCtx.det (genFieldCtx c) m
          | _ => argErr ("matdet", "expected t_MAT")
    end

  fun matdetint (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntMat.detInt (genToIntMat "matdetint" (expect1 "matdetint" xs)))

  fun clearRatMatDenom (rm : RatMat.t) : IntMat.t * IntInf.int =
    let
      val rows = RatMat.toRows rm
      val d =
        Vector.foldl (fn (row, acc) =>
          Vector.foldl (fn (q, a) => FactorInt.lcm (a, Rational.den q)) acc row) (IntInf.fromInt 1) rows
      val intRows = Vector.map (fn row =>
        Vector.map (fn q => IntInf.* (Rational.num q, IntInf.quot (d, Rational.den q))) row) rows
    in
      (IntMat.fromRows intRows, d)
    end

  fun matadjoint (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm =
        case xs of
            [a] => a
          | [a, gf] => let val _ = asSmallInt "matadjoint" gf in a end
          | _ => argErr ("matadjoint", "expected (M) or (M, flag)")
    in
      if isIntMatGen gm then intMatToGen (IntMat.adjoint (genToIntMat "matadjoint" gm))
      else if isRatMatGen gm then
        let
          val rm = genToRatMat "matadjoint" gm
          val nr = RatMat.rows rm
          val nc = RatMat.cols rm
        in
          if nr <> nc then
            MathError.raiseError (MathError.DimensionMismatch, "PariPart1.matadjoint", "matrix must be square")
          else if nr = 0 then PariGen.GMat (Vector.fromList [])
          else
            let
              val (im, d) = clearRatMatDenom rm
              val adjI = IntMat.adjoint im
              val scale = RingCtx.pow RingCtx.intRingCtx (d, IntInf.fromInt (nr - 1))
              val adjRows = IntMat.toRows adjI
            in
              PariGen.GMat (Vector.map (fn row =>
                Vector.map (fn v => ratToGen (Rational.make (v, scale))) row) adjRows)
            end
        end
      else argErr ("matadjoint", "expected integer or rational matrix")
    end

  fun matpermanent (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntMat.permanent (genToIntMat "matpermanent" (expect1 "matpermanent" xs)))

  fun matrank (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val gm = expect1 "matrank" xs
    in
      if isIntMatGen gm then PariGen.GInt (IntInf.fromInt (IntMat.rank (genToIntMat "matrank" gm)))
      else if isRatMatGen gm then PariGen.GInt (IntInf.fromInt (RatMat.rank (genToRatMat "matrank" gm)))
      else
        case gm of
            PariGen.GMat m => PariGen.GInt (IntInf.fromInt (MatCtx.rank (genFieldCtx c) m))
          | _ => argErr ("matrank", "expected t_MAT")
    end

  fun matindexrank (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm = expect1 "matindexrank" xs
      val im =
        if isIntMatGen gm then genToIntMat "matindexrank" gm
        else #1 (clearRatMatDenom (genToRatMat "matindexrank" gm))
      val (rs, cs) = IntMat.indexRank im
      fun toVecSmall1 v = PariGen.GVecSmall (Vector.map (fn i => i + 1) v)
    in
      PariGen.GVec (Vector.fromList [toVecSmall1 rs, toVecSmall1 cs])
    end

  fun charpoly (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, v) =
        case xs of
            [a] => (a, "x")
          | [a, PariGen.GStr vn] => (a, vn)
          | [a, PariGen.GPol (vn, _)] => (a, vn)
          | [a, PariGen.GStr vn, _] => (a, vn)
          | [a, PariGen.GPol (vn, _), _] => (a, vn)
          | _ => argErr ("charpoly", "expected (x, [v], [flag])")
    in
      if isIntMatGen gm then intPolyToGen (v, IntMat.charPoly (genToIntMat "charpoly" gm))
      else if isRatMatGen gm then ratPolyToGen (v, RatMat.charPoly (genToRatMat "charpoly" gm))
      else
        case gm of
            PariGen.GMat m => PariGen.GPol (v, MatCtx.charPoly (genFieldCtx c) m)
          | _ => argErr ("charpoly", "expected t_MAT")
    end

  fun minpoly (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, v) =
        case xs of
            [a] => (a, "x")
          | [a, PariGen.GStr vn] => (a, vn)
          | [a, PariGen.GPol (vn, _)] => (a, vn)
          | _ => argErr ("minpoly", "expected (x, [v])")
    in
      if isIntMatGen gm then intPolyToGen (v, IntMat.minPoly (genToIntMat "minpoly" gm))
      else if isRatMatGen gm then ratPolyToGen (v, RatMat.minPoly (genToRatMat "minpoly" gm))
      else
        case gm of
            PariGen.GMat m => PariGen.GPol (v, MatCtx.minPoly (genFieldCtx c) m)
          | _ => argErr ("minpoly", "expected t_MAT")
    end

  fun intMatColRev (m : IntMat.t) : IntMat.t =
    let
      val nr = IntMat.rows m
      val nc = IntMat.cols m
    in
      IntMat.tabulate (nr, nc, fn (i, j) => IntMat.sub (m, i, nc - 1 - j))
    end

  fun intMatRowRev (m : IntMat.t) : IntMat.t =
    let
      val nr = IntMat.rows m
      val nc = IntMat.cols m
    in
      IntMat.tabulate (nr, nc, fn (i, j) => IntMat.sub (m, nr - 1 - i, j))
    end

  fun intMatAntiTranspose (m : IntMat.t) : IntMat.t =
    let
      val nr = IntMat.rows m
      val nc = IntMat.cols m
    in
      IntMat.tabulate (nc, nr, fn (i, j) => IntMat.sub (m, nr - 1 - j, nc - 1 - i))
    end

  fun mathnf (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gm] => intMatToGen (IntMat.colHnf (genToIntMat "mathnf" gm))
      | [gm, gf] =>
          if asSmallInt "mathnf" gf = 1 orelse asSmallInt "mathnf" gf = 4 then
            let val {h, u} = IntMat.colHnfWithTransform (genToIntMat "mathnf" gm)
            in PariGen.GVec (Vector.fromList [intMatToGen h, intMatToGen u]) end
          else intMatToGen (IntMat.colHnf (genToIntMat "mathnf" gm))
      | _ => argErr ("mathnf", "expected (x) or (x, flag)")

  fun mathnfmod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, gd) = expect2 "mathnfmod" xs
      val im = genToIntMat "mathnfmod" gm
    in
      intMatToGen (intMatAntiTranspose (IntMat.hnfMod (intMatColRev (IntMat.transpose im), asInt "mathnfmod" gd)))
    end

  fun mathnfmodid (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, gd) = expect2 "mathnfmodid" xs
      val im = genToIntMat "mathnfmodid" gm
    in
      intMatToGen (intMatAntiTranspose (IntMat.hnfModId (intMatColRev (IntMat.transpose im), asInt "mathnfmodid" gd)))
    end

  fun matsnf (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, f) =
        case xs of
            [a] => (a, 0)
          | [a, gf] => (a, asSmallInt "matsnf" gf)
          | _ => argErr ("matsnf", "expected (x) or (x, flag)")
      val _ =
        if f < 0 then MathError.raiseError (MathError.Domain, "PariPart1.matsnf", "flag must be >= 0") else ()
      val wantUV = (f mod 2) <> 0
      val dropOnes = ((f div 4) mod 2) <> 0
      val im = genToIntMat "matsnf" gm
    in
      if wantUV then
        let
          val nr = IntMat.rows im
          val nc = IntMat.cols im
          val {u, v, d} = IntMat.snfWithTransforms im
          val uPari = intMatRowRev u
          val vPari = intMatColRev v
          val lenD = Vector.length d
          val dMat = PariGen.GMat (Vector.tabulate (nr, fn i =>
            Vector.tabulate (nc, fn j =>
              let
                val ri = nr - 1 - i
                val cj = nc - 1 - j
              in
                if ri = cj andalso ri < lenD then PariGen.GInt (Vector.sub (d, ri))
                else PariGen.GInt (IntInf.fromInt 0)
              end)))
        in
          PariGen.GVec (Vector.fromList [intMatToGen uPari, intMatToGen vPari, dMat])
        end
      else
        let
          val dAsc = IntMat.snf im
          val k = Vector.length dAsc
          val dDesc = Vector.tabulate (k, fn i => Vector.sub (dAsc, k - 1 - i))
          val out =
            if dropOnes then
              Vector.fromList (List.filter (fn x => x <> IntInf.fromInt 1) (Vector.foldr op :: [] dDesc))
            else dDesc
        in
          PariGen.GVec (Vector.map PariGen.GInt out)
        end
    end

  fun snfrank (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gd, rOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gr] => (a, SOME (asSmallInt "snfrank" gr))
          | _ => argErr ("snfrank", "expected (d) or (d, r)")
      val dPari = Vector.map (asInt "snfrank") (asVec "snfrank" gd)
      val len = Vector.length dPari
      val dAsc = Vector.tabulate (len, fn i => Vector.sub (dPari, len - 1 - i))
    in
      PariGen.GInt (IntInf.fromInt (IntMat.snfRank (dAsc, rOpt)))
    end

  fun matker (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, flag) =
        case xs of
            [a] => (a, 0)
          | [a, gf] => (a, asSmallInt "matker" gf)
          | _ => argErr ("matker", "expected (x) or (x, flag)")
    in
      if flag = 1 andalso isIntMatGen gm then intMatToGen (IntMat.rightKerInt (genToIntMat "matker" gm))
      else if isRatMatGen gm then ratMatToGen (RatMat.rightKer (genToRatMat "matker" gm))
      else
        case gm of
            PariGen.GMat m => PariGen.GMat (MatCtx.rightKer (genFieldCtx c) m)
          | _ => argErr ("matker", "expected t_MAT")
    end

  fun matkerint (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    intMatToGen (IntMat.rightKerInt (genToIntMat "matkerint" (expect1 "matkerint" xs)))

  fun matimage (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val gm = expect1 "matimage" xs
    in
      if isRatMatGen gm then ratMatToGen (RatMat.colSpace (genToRatMat "matimage" gm))
      else
        case gm of
            PariGen.GMat m => PariGen.GMat (MatCtx.colSpace (genFieldCtx c) m)
          | _ => argErr ("matimage", "expected t_MAT")
    end

  fun matimagecompl (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val idxs = RatMat.imageCompl (genToRatMat "matimagecompl" (expect1 "matimagecompl" xs))
    in
      PariGen.GVecSmall (Vector.map (fn i => i + 1) idxs)
    end

  fun matintersect (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (ga, gb) = expect2 "matintersect" xs
    in
      if isRatMatGen ga andalso isRatMatGen gb then
        ratMatToGen (RatMat.transpose
          (RatMat.intersect (RatMat.transpose (genToRatMat "matintersect" ga),
                             RatMat.transpose (genToRatMat "matintersect" gb))))
      else
        case (ga, gb) of
            (PariGen.GMat ma, PariGen.GMat mb) =>
              let
                val (ra, ca) = matDims ("matintersect", ma)
                val (rb, cb) = matDims ("matintersect", mb)
              in
                if ra <> rb then
                  MathError.raiseError (MathError.DimensionMismatch, "PariPart1.matintersect", "row counts differ")
                else if ra = 0 orelse ca = 0 orelse cb = 0 then
                  PariGen.GMat (Vector.fromList [])
                else
                  PariGen.GMat (MatCtx.transpose
                    (MatCtx.intersect (genFieldCtx c) (MatCtx.transpose ma, MatCtx.transpose mb)))
              end
          | _ => argErr ("matintersect", "expected two t_MAT")
    end

  fun matsupplement (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val gm = expect1 "matsupplement" xs
    in
      if isRatMatGen gm then
        ratMatToGen (RatMat.transpose (RatMat.supplement (RatMat.transpose (genToRatMat "matsupplement" gm))))
      else
        case gm of
            PariGen.GMat m =>
              let
                val (nr, nc) = matDims ("matsupplement", m)
              in
                if nr = 0 then PariGen.GMat (Vector.fromList [])
                else if nc = 0 then
                  PariGen.GMat (Vector.tabulate (nr, fn i =>
                    Vector.tabulate (nr, fn j =>
                      PariGen.GInt (IntInf.fromInt (if i = j then 1 else 0)))))
                else
                  PariGen.GMat (MatCtx.transpose (MatCtx.supplement (genFieldCtx c) (MatCtx.transpose m)))
              end
          | _ => argErr ("matsupplement", "expected t_MAT")
    end

  fun matsolve (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "matsolve" xs
      val rhsIsCol = case gb of PariGen.GCol _ => true | _ => false
      val rhsMat =
        case gb of
            PariGen.GCol v => PariGen.GMat (Vector.map (fn x => Vector.fromList [x]) v)
          | _ => gb
    in
      if isRatMatGen ga andalso isRatMatGen rhsMat then
        case RatMat.solveRightOpt (genToRatMat "matsolve" ga, genToRatMat "matsolve" rhsMat) of
            SOME sol =>
              if rhsIsCol then
                PariGen.GCol (Vector.map (fn row => ratToGen (Vector.sub (row, 0))) (RatMat.toRows sol))
              else ratMatToGen sol
          | NONE => MathError.raiseError (MathError.Singular, "PariPart1.matsolve", "singular matrix")
      else
        case (ga, rhsMat) of
            (PariGen.GMat ma, PariGen.GMat mb) =>
              (case MatCtx.solveRightOpt (genFieldCtx c) (ma, mb) of
                   SOME sol =>
                     if rhsIsCol then PariGen.GCol (Vector.map (fn row => Vector.sub (row, 0)) sol)
                     else PariGen.GMat sol
                 | NONE => MathError.raiseError (MathError.Singular, "PariPart1.matsolve", "singular matrix"))
          | _ => argErr ("matsolve", "expected matrix and rhs")
    end

  fun matinverseimage (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "matinverseimage" xs
      val rhsIsCol = case gb of PariGen.GCol _ => true | _ => false
      val emptyResult = if rhsIsCol then PariGen.GCol (Vector.fromList []) else PariGen.GMat (Vector.fromList [])
      val rhsMat =
        case gb of
            PariGen.GCol v => PariGen.GMat (Vector.map (fn x => Vector.fromList [x]) v)
          | _ => gb
    in
      if isRatMatGen ga andalso isRatMatGen rhsMat then
        let
          val ra = genToRatMat "matinverseimage" ga
          val rb = genToRatMat "matinverseimage" rhsMat
        in
          case Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose ra, RatMat.transpose rb)) of
              SOME sol =>
                if rhsIsCol then
                  PariGen.GCol (Vector.map (fn row => ratToGen (Vector.sub (row, 0))) (RatMat.toRows sol))
                else ratMatToGen sol
            | NONE => emptyResult
        end
      else
        case (ga, rhsMat) of
            (PariGen.GMat ma, PariGen.GMat mb) =>
              let
                val (ra, ca) = matDims ("matinverseimage", ma)
                val (rb, cb) = matDims ("matinverseimage", mb)
                val solOpt =
                  if ra <> rb then
                    MathError.raiseError (MathError.DimensionMismatch, "PariPart1.matinverseimage", "row counts differ")
                  else if cb = 0 then SOME (Vector.fromList [])
                  else if ra = 0 then
                    SOME (Vector.tabulate (ca, fn _ => Vector.tabulate (cb, fn _ => PariGen.GInt (IntInf.fromInt 0))))
                  else if ca = 0 then
                    let
                      val allZero = Vector.all (Vector.all isZeroGen) mb
                    in
                      if allZero then SOME (Vector.fromList []) else NONE
                    end
                  else
                    Option.map MatCtx.transpose
                      (MatCtx.inverseImage (genFieldCtx c) (MatCtx.transpose ma, MatCtx.transpose mb))
              in
                case solOpt of
                    SOME sol =>
                      if rhsIsCol then PariGen.GCol (Vector.map (fn row => Vector.sub (row, 0)) sol)
                      else PariGen.GMat sol
                  | NONE => emptyResult
              end
          | _ => argErr ("matinverseimage", "expected matrix and rhs")
    end

  fun matfrobenius (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, flag, vName) =
        case xs of
            [a] => (a, 0, "x")
          | [a, gf] => (a, asSmallInt "matfrobenius" gf, "x")
          | [a, gf, gv] => (a, asSmallInt "matfrobenius" gf, optVarName "matfrobenius" gv)
          | _ => argErr ("matfrobenius", "expected (M), (M, flag), or (M, flag, v)")
      val rm = genToRatMat "matfrobenius" gm
      val {form = fRow, basis = bRow, invariantFactors} = RatMat.frobenius (RatMat.transpose rm)
      val form = RatMat.transpose fRow
    in
      if flag = 0 then ratMatToGen form
      else if flag = 1 then PariGen.GVec (Vector.fromList (List.map (fn p => ratPolyToGen (vName, p)) invariantFactors))
      else if flag = 2 then
        let
          val basis =
            case RatMat.invOpt (RatMat.transpose bRow) of
                SOME p => p
              | NONE => MathError.raiseError (MathError.Singular, "PariPart1.matfrobenius", "singular Frobenius basis")
        in
          PariGen.GVec (Vector.fromList [ratMatToGen form, ratMatToGen basis])
        end
      else MathError.raiseError (MathError.Domain, "PariPart1.matfrobenius", "flag must be 0, 1, or 2")
    end

  fun mathess (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    ratMatToGen (RatMat.hessenberg (genToRatMat "mathess" (expect1 "mathess" xs)))

  fun matrixqz (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, p) =
        case xs of
            [a] => (a, IntInf.fromInt 0)
          | [a, gp] => (a, asInt "matrixqz" gp)
          | _ => argErr ("matrixqz", "expected (A) or (A, p)")
      val im = genToIntMat "matrixqz" gm
    in
      intMatToGen (IntMat.colHnf (IntMat.transpose (IntMat.saturate (IntMat.transpose im, p))))
    end

  fun matdetmod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (ga, gd) = expect2 "matdetmod" xs
    in PariGen.GInt (MatCtx.detMod (genToIntMat "matdetmod" ga, asInt "matdetmod" gd)) end

  fun matkermod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gd) = expect2 "matkermod" xs
      val im = genToIntMat "matkermod" ga
    in
      intMatToGen (intMatAntiTranspose (MatCtx.kerMod (intMatRowRev (IntMat.transpose im), asInt "matkermod" gd)))
    end

  fun matimagemod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gd) = expect2 "matimagemod" xs
      val im = genToIntMat "matimagemod" ga
    in
      intMatToGen (intMatAntiTranspose (MatCtx.imageMod (intMatColRev (IntMat.transpose im), asInt "matimagemod" gd)))
    end

  fun matinvmod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (ga, gd) = expect2 "matinvmod" xs
    in
      case MatCtx.invMod (genToIntMat "matinvmod" ga, asInt "matinvmod" gd) of
          SOME m => intMatToGen m
        | NONE => PariGen.GVec (Vector.fromList [])
    end

  fun matmodhnf (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gd) = expect2 "matmodhnf" xs
      val im = genToIntMat "matmodhnf" ga
    in
      intMatToGen (intMatAntiTranspose (MatCtx.modHnf (intMatColRev (IntMat.transpose im), asInt "matmodhnf" gd)))
    end

  fun matsolvemod (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gd, gb, flag) =
        case xs of
            [a, d, b] => (a, d, b, false)
          | [a, d, b, f] => (a, d, b, asBoolFlag "matsolvemod" f)
          | _ => argErr ("matsolvemod", "expected (M, D, Y, [flag])")
      val m = genToIntMat "matsolvemod" ga
      val dVec =
        case gd of
            PariGen.GInt d => Vector.tabulate (IntMat.rows m, fn _ => d)
          | _ => Vector.map (asInt "matsolvemod") (asVec "matsolvemod" gd)
      val yVec = Vector.map (asInt "matsolvemod") (asVec "matsolvemod" gb)
    in
      case MatCtx.solveMod (intMatRowRev (IntMat.transpose m), dVec, yVec, flag) of
          NONE => PariGen.GInt (IntInf.fromInt 0)
        | SOME (w0, kerRowB) =>
            let
              val cLen = Vector.length w0
              val x0 = Vector.tabulate (cLen, fn i => Vector.sub (w0, cLen - 1 - i))
              val xCol = PariGen.GCol (Vector.map PariGen.GInt x0)
            in
              if flag then PariGen.GVec (Vector.fromList [xCol, intMatToGen (intMatAntiTranspose kerRowB)])
              else xCol
            end
    end

  fun matreduce (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm = expect1 "matreduce" xs
      val pairs =
        case gm of
            PariGen.GMat m =>
              Vector.foldr (fn (row, acc) =>
                if Vector.length row = 2 then
                  (Vector.sub (row, 0), asInt "matreduce" (Vector.sub (row, 1))) :: acc
                else argErr ("matreduce", "expected 2-column matrix")) [] m
          | _ => List.map (fn x => (x, IntInf.fromInt 1)) (asVecList "matreduce" gm)
      val reduced = MatCtx.matReduce (gCmp c) pairs
    in
      PariGen.GMat (Vector.fromList (List.map (fn (k, e) => Vector.fromList [k, PariGen.GInt e]) reduced))
    end

  fun matrix (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (nr, nc, fOpt) =
        case xs of
            [] => (0, 0, NONE)
          | [gm] => (asSmallInt "matrix" gm, asSmallInt "matrix" gm, NONE)
          | [gm, gn] => (asSmallInt "matrix" gm, asSmallInt "matrix" gn, NONE)
          | [gm, gn, gf] => (asSmallInt "matrix" gm, asSmallInt "matrix" gn, SOME (asClosure "matrix" gf))
          | _ => argErr ("matrix", "expected 0 to 3 arguments")
      val _ = MathBudget.checkMatrixDim (#budget c, "PariPart1.matrix", nr, nc)
    in
      PariGen.GMat (Vector.tabulate (nr, fn i =>
        Vector.tabulate (nc, fn j =>
          case fOpt of
              NONE => PariGen.GInt (IntInf.fromInt 0)
            | SOME f => f (c, [PariGen.GInt (IntInf.fromInt (i + 1)), PariGen.GInt (IntInf.fromInt (j + 1))]))))
    end

  fun vector (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, fOpt) =
        case xs of
            [] => (0, NONE)
          | [gn] => (asSmallInt "vector" gn, NONE)
          | [gn, gf] => (asSmallInt "vector" gn, SOME (asClosure "vector" gf))
          | _ => argErr ("vector", "expected 0 to 2 arguments")
      val _ = checkBudgetCount (#budget c, "PariPart1.vector", n)
    in
      PariGen.GVec (Vector.tabulate (n, fn i =>
        case fOpt of
            NONE => PariGen.GInt (IntInf.fromInt 0)
          | SOME f => f (c, [PariGen.GInt (IntInf.fromInt (i + 1))])))
    end

  fun vectorv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case vector c xs of
        PariGen.GVec v => PariGen.GCol v
      | g => g

  fun vectorsmall (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (n, fOpt) =
        case xs of
            [] => (0, NONE)
          | [gn] => (asSmallInt "vectorsmall" gn, NONE)
          | [gn, gf] => (asSmallInt "vectorsmall" gn, SOME (asClosure "vectorsmall" gf))
          | _ => argErr ("vectorsmall", "expected 0 to 2 arguments")
      val _ = checkBudgetCount (#budget c, "PariPart1.vectorsmall", n)
    in
      PariGen.GVecSmall (Vector.tabulate (n, fn i =>
        case fOpt of
            NONE => 0
          | SOME f => asSmallInt "vectorsmall" (f (c, [PariGen.GInt (IntInf.fromInt (i + 1))]))))
    end

  fun powers (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn, x0Opt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, x0] => (a, b, SOME x0)
          | _ => argErr ("powers", "expected (x, n) or (x, n, x0)")
      val n = asSmallInt "powers" gn
    in
      if n < 0 then PariGen.GVec (Vector.fromList [])
      else
        let
          val _ = checkBudgetCount (#budget c, "PariPart1.powers", n + 1)
          val init = case x0Opt of SOME x0 => x0 | NONE => gOneFor "powers" gx
          fun loop i cur acc =
            if i > n then Vector.fromList (List.rev acc)
            else loop (i + 1) (gMul c (cur, gx)) (cur :: acc)
        in
          PariGen.GVec (loop 0 init [])
        end
    end

  (* ---- Lattices (14 Lattice functions) ---- *)

  fun qflll (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, flag) =
        case xs of
            [a] => (a, 0)
          | [a, gf] => (a, asSmallInt "qflll" gf)
          | _ => argErr ("qflll", "expected (x) or (x, flag)")
      val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
    in
      if isIntMatGen gx then
        intMatToGen (IntMat.transpose
          (Lattice.lll {delta = delta, removeDeps = (flag = 1 orelse flag = 8)}
             (IntMat.transpose (genToIntMat "qflll" gx))))
      else
        case gx of
            PariGen.GMat m =>
              let
                val (nr, nc) = matDims ("qflll", m)
                val rmT =
                  BallLinAlg.realFromRows (Vector.tabulate (nc, fn j =>
                    Vector.tabulate (nr, fn i => PariGen.toRealBall (c, Vector.sub (Vector.sub (m, i), j)))))
              in
                intMatToGen (IntMat.transpose (Lattice.lllBall (#bitPrec c) {delta = delta} rmT))
              end
          | _ => argErr ("qflll", "expected real or integer matrix")
    end

  fun qflllgram (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gx = case xs of [a] => a | [a, _] => a | _ => argErr ("qflllgram", "expected (G) or (G, flag)")
      val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
    in
      intMatToGen (IntMat.transpose (Lattice.lllGram {delta = delta} (genToIntMat "qflllgram" gx)))
    end

  fun lindep (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gv, bitOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gb] =>
              let val b = asSmallInt "lindep" gb
              in (a, if b <= 0 then NONE else SOME b) end
          | _ => argErr ("lindep", "expected (v) or (v, flag)")
      val cbv = Vector.map (fn x => PariGen.toComplexBall (c, x)) (asVec "lindep" gv)
    in
      PariGen.GCol (Vector.map PariGen.GInt (Lattice.linDep (#bitPrec c) {bitDrop = bitOpt} cbv))
    end

  fun algdep (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gz, gk, bitOpt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, gb] =>
              let val b0 = asSmallInt "algdep" gb
              in (a, b, if b0 <= 0 then NONE else SOME b0) end
          | _ => argErr ("algdep", "expected (z, k) or (z, k, flag)")
      val ip = Lattice.algDep (#bitPrec c) {degree = asSmallInt "algdep" gk, bitDrop = bitOpt}
                              (PariGen.toComplexBall (c, gz))
    in
      intPolyToGen ("x", ip)
    end

  fun qfminim (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gbOpt, gmOpt) =
        case xs of
            [a] => (a, NONE, NONE)
          | [a, b] => (a, SOME (asInt "qfminim" b), NONE)
          | [a, b, m] => (a, SOME (asInt "qfminim" b), SOME (asSmallInt "qfminim" m))
          | [a, b, m, _] => (a, SOME (asInt "qfminim" b), SOME (asSmallInt "qfminim" m))
          | _ => argErr ("qfminim", "expected 1 to 4 arguments")
      val {count, maxNorm, vectors} =
        Lattice.qfMinim {gram = genToIntMat "qfminim" ga, boundOpt = gbOpt, maxVecsOpt = gmOpt}
      val matCols =
        if List.null vectors then PariGen.GMat (Vector.fromList [])
        else
          let
            val dim = Vector.length (hd vectors)
            val rows = Vector.tabulate (dim, fn i =>
              Vector.fromList (List.map (fn v => PariGen.GInt (Vector.sub (v, i))) vectors))
          in
            PariGen.GMat rows
          end
    in
      PariGen.GVec (Vector.fromList [PariGen.GInt count, ratToGen maxNorm, matCols])
    end

  fun qfcvp (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gt, gbOpt, gmOpt) =
        case xs of
            [a, t] => (a, t, NONE, NONE)
          | [a, t, b] => (a, t, SOME (PariGen.toRealBall (c, b)), NONE)
          | [a, t, b, m] => (a, t, SOME (PariGen.toRealBall (c, b)), SOME (asSmallInt "qfcvp" m))
          | _ => argErr ("qfcvp", "expected 2 to 4 arguments")
      val target = Vector.map (fn x => PariGen.toRealBall (c, x)) (asVec "qfcvp" gt)
      val {count, maxDist, vectors} =
        Lattice.qfCvp (#bitPrec c) {gram = genToIntMat "qfcvp" ga, target = target, boundOpt = gbOpt, maxVecsOpt = gmOpt}
      val matCols =
        if List.null vectors then PariGen.GMat (Vector.fromList [])
        else
          let
            val dim = Vector.length (hd vectors)
            val rows = Vector.tabulate (dim, fn i =>
              Vector.fromList (List.map (fn v => PariGen.GInt (Vector.sub (v, i))) vectors))
          in
            PariGen.GMat rows
          end
    in
      PariGen.GVec (Vector.fromList [PariGen.GInt count, PariGen.GReal maxDist, matCols])
    end

  fun qfrep (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, oddOnly) =
        case xs of
            [a, b] => (a, b, false)
          | [a, b, f] => (a, b, asBoolFlag "qfrep" f)
          | _ => argErr ("qfrep", "expected (a, B) or (a, B, flag)")
      val reps = Lattice.qfRep {gram = genToIntMat "qfrep" ga, bound = asSmallInt "qfrep" gb, oddOnly = oddOnly}
    in
      PariGen.GVec (Vector.map PariGen.GInt reps)
    end

  fun forqfvec (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, fOpt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, gf] => (a, b, SOME (asClosure "forqfvec" gf))
          | _ => argErr ("forqfvec", "expected (a, B) or (a, B, expr)")
      val strm = Lattice.forQfVec (genToIntMat "forqfvec" ga, asInt "forqfvec" gb)
    in
      case fOpt of
          SOME f =>
            (MathIter.app (fn v => ignore (f (c, [PariGen.GCol (Vector.map PariGen.GInt v)]))) strm;
             PariGen.GInt (IntInf.fromInt 0))
        | NONE =>
            let
              val vs = MathIter.fold (fn (v, acc) => PariGen.GCol (Vector.map PariGen.GInt v) :: acc) [] strm
            in
              PariGen.GVec (Vector.fromList (List.rev vs))
            end
    end

  fun qfauto (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gram, extra) =
        case xs of
            [PariGen.GVec v] =>
              if Vector.length v = 0 then argErr ("qfauto", "empty vector")
              else (genToIntMat "qfauto" (Vector.sub (v, 0)),
                    List.tabulate (Vector.length v - 1, fn i => genToIntMat "qfauto" (Vector.sub (v, i + 1))))
          | [ga] => (genToIntMat "qfauto" ga, [])
          | [ga, _] => (genToIntMat "qfauto" ga, [])
          | _ => argErr ("qfauto", "expected (G) or (G, fl)")
      val {order, generators} = Lattice.qfAuto (gram, extra)
    in
      PariGen.GVec (Vector.fromList [
        PariGen.GInt order,
        PariGen.GVec (Vector.fromList (List.map (intMatToGen o IntMat.transpose) generators))
      ])
    end

  fun qfautoexport (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, flag) =
        case xs of
            [a] => (a, 0)
          | [a, gf] => (a, asSmallInt "qfautoexport" gf)
          | _ => argErr ("qfautoexport", "expected (G) or (G, flag)")
      val grp : Lattice.auto_group =
        case gg of
            PariGen.GVec v =>
              if Vector.length v = 2 then
                {order = asInt "qfautoexport" (Vector.sub (v, 0)),
                 generators = List.map (genToIntMat "qfautoexport") (asVecList "qfautoexport" (Vector.sub (v, 1)))}
              else argErr ("qfautoexport", "expected [order, gens]")
          | _ => argErr ("qfautoexport", "expected qfauto result")
      val fmt = if flag = 0 then "gap" else "magma"
    in
      PariGen.GStr (Lattice.qfAutoExport (grp, fmt))
    end

  fun qfisominit (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, maxOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gm] => (a, SOME (asInt "qfisominit" gm))
          | [a, gm, _] => (a, SOME (asInt "qfisominit" gm))
          | _ => argErr ("qfisominit", "expected (F, [m])")
    in
      PariGen.GIsomData (Lattice.qfIsomInit (genToIntMat "qfisominit" ga, maxOpt))
    end

  fun qfisom (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g1, g2) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | [a, b, _, _] => (a, b)
          | _ => argErr ("qfisom", "expected (G, H)")
      val data =
        case g1 of
            PariGen.GIsomData d => d
          | _ => Lattice.qfIsomInit (genToIntMat "qfisom" g1, NONE)
    in
      case Lattice.qfIsom (data, genToIntMat "qfisom" g2) of
          SOME t => intMatToGen (IntMat.transpose t)
        | NONE => PariGen.GInt (IntInf.fromInt 0)
    end

  fun qforbits (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, gvs) = expect2 "qforbits" xs
      val grp : Lattice.auto_group =
        case gg of
            PariGen.GVec v =>
              if Vector.length v = 2 then
                {order = asInt "qforbits" (Vector.sub (v, 0)),
                 generators = List.map (IntMat.transpose o genToIntMat "qforbits") (asVecList "qforbits" (Vector.sub (v, 1)))}
              else argErr ("qforbits", "expected [order, gens]")
          | _ => argErr ("qforbits", "expected qfauto group")
      val vecs = List.map (fn v => Vector.map (asInt "qforbits") (asVec "qforbits" v)) (asVecList "qforbits" gvs)
      val orbs = Lattice.qfOrbits (grp, vecs)
    in
      PariGen.GVec (Vector.fromList (List.map (fn orb =>
        PariGen.GVec (Vector.fromList (List.map (fn v => PariGen.GCol (Vector.map PariGen.GInt v)) orb))) orbs))
    end

  fun qfperfection (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GInt (IntInf.fromInt (Lattice.qfPerfection (genToIntMat "qfperfection" (expect1 "qfperfection" xs))))

  (* ---- Quadratic forms & Ball linear algebra (15 QuadForm functions) ---- *)

  fun qfbil (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gy, gqOpt) =
        case xs of
            [x, y] => (x, y, NONE)
          | [x, y, q] => (x, y, SOME q)
          | _ => argErr ("qfbil", "expected (x, y) or (x, y, q)")
      val vx = Vector.map (asRat "qfbil") (asVec "qfbil" gx)
      val vy = Vector.map (asRat "qfbil") (asVec "qfbil" gy)
      val qm = case gqOpt of SOME q => genToRatMat "qfbil" q | NONE => RatMat.identity (Vector.length vx)
    in
      ratToGen (QuadForm.bil (qm, vx, vy))
    end

  fun qfeval (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gq, gx) =
        case xs of
            [q, x] => (q, x)
          | [x] => (PariGen.GMat (Vector.fromList []), x)
          | _ => argErr ("qfeval", "expected (q, x) or (x)")
      val qm = case gq of PariGen.GMat m => if Vector.length m = 0 then RatMat.identity (Vector.length (asVec "qfeval" gx))
                                            else genToRatMat "qfeval" gq
                        | _ => argErr ("qfeval", "expected matrix")
    in
      case gx of
          PariGen.GMat _ => ratMatToGen (QuadForm.evalMat (qm, genToRatMat "qfeval" gx))
        | _ => ratToGen (QuadForm.eval (qm, Vector.map (asRat "qfeval") (asVec "qfeval" gx)))
    end

  fun qfnorm (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [x] => qfeval c [x]
      | [x, q] => qfeval c [q, x]
      | _ => argErr ("qfnorm", "expected (x) or (x, q)")

  fun qfgaussred (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val {transform, diag} = QuadForm.gaussRed (genToRatMat "qfgaussred" (expect1 "qfgaussred" xs))
      val n = Vector.length diag
      val rows = RatMat.toRows transform
    in
      PariGen.GMat (Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if i = j then ratToGen (Vector.sub (diag, i))
          else ratToGen (Vector.sub (Vector.sub (rows, i), j)))))
    end

  fun qfsign (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (pos, neg) = QuadForm.sign (genToRatMat "qfsign" (expect1 "qfsign" xs))
    in PariGen.GVec (Vector.fromList [PariGen.GInt (IntInf.fromInt pos), PariGen.GInt (IntInf.fromInt neg)]) end

  fun qfcholesky (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case BallLinAlg.cholesky (#bitPrec c) (genToRealMat c "qfcholesky" (expect1 "qfcholesky" xs)) of
        SOME r => realMatToGen r
      | NONE => PariGen.GInt (IntInf.fromInt 0)

  fun qfjacobi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val {values, vectors} = BallLinAlg.jacobi (#bitPrec c) (genToRealMat c "qfjacobi" (expect1 "qfjacobi" xs))
    in
      PariGen.GVec (Vector.fromList [PariGen.GCol (Vector.map PariGen.GReal values), realMatToGen vectors])
    end

  fun qfminimize (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val {form, transform, scale} = QuadForm.minimize (genToIntMat "qfminimize" (expect1 "qfminimize" xs))
    in
      PariGen.GVec (Vector.fromList [intMatToGen form, ratMatToGen transform, PariGen.GInt scale])
    end

  fun qfsolve (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    case QuadForm.solve (genToIntMat "qfsolve" (expect1 "qfsolve" xs)) of
        QuadForm.Isotropic v => PariGen.GCol (Vector.map PariGen.GInt v)
      | QuadForm.LocalObstruction p => PariGen.GInt p

  fun qfparam (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gg, gsol, flag) =
        case xs of
            [a, b] => (a, b, false)
          | [a, b, f] => (a, b, asBoolFlag "qfparam" f)
          | _ => argErr ("qfparam", "expected (G, sol) or (G, sol, flag)")
      val sol = Vector.map (asInt "qfparam") (asVec "qfparam" gsol)
      val ps = QuadForm.param (genToIntMat "qfparam" gg, sol, flag)
    in
      PariGen.GVec (Vector.map (fn p => intPolyToGen ("x", p)) ps)
    end

  fun matqr (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gm = case xs of [a] => a | [a, _] => a | _ => argErr ("matqr", "expected (x) or (x, flag)")
      val {q, r} = BallLinAlg.matQr (#bitPrec c) (genToComplexMat c "matqr" gm)
    in
      PariGen.GVec (Vector.fromList [complexMatToGen q, complexMatToGen r])
    end

  fun mathouseholder (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gq, gu) = expect2 "mathouseholder" xs
      val uMat = case gu of PariGen.GMat _ => genToComplexMat c "mathouseholder" gu
                          | PariGen.GCol v => BallLinAlg.complexFromRows (Vector.map (fn x => Vector.fromList [PariGen.toComplexBall (c, x)]) v)
                          | _ => argErr ("mathouseholder", "expected vector or matrix")
      val res = BallLinAlg.matHouseholder (#bitPrec c) (genToComplexMat c "mathouseholder" gq, uMat)
    in
      case gu of
          PariGen.GCol _ =>
            PariGen.GCol (Vector.fromList (List.map (fn row => cballToGen (hd row)) (BallLinAlg.complexToLists res)))
        | _ => complexMatToGen res
    end

  fun mateigen (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, flag) =
        case xs of
            [a] => (a, false)
          | [a, gf] => (a, asBoolFlag "mateigen" gf)
          | _ => argErr ("mateigen", "expected (x) or (x, flag)")
      val {values, vectors} = BallLinAlg.matEigen (#bitPrec c) (genToComplexMat c "mateigen" gm)
    in
      if flag then PariGen.GVec (Vector.fromList [PariGen.GCol (Vector.fromList (List.map cballToGen values)), complexMatToGen vectors])
      else complexMatToGen vectors
    end

  fun norml2 (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gv = expect1 "norml2" xs
      val vec =
        case gv of
            PariGen.GMat m =>
              Vector.concat (List.tabulate (Vector.length m, fn i => Vector.sub (m, i)))
          | _ => asVec "norml2" gv
      val cbs = Vector.map (fn x => PariGen.toComplexBall (c, x)) vec
    in
      PariGen.GReal (BallLinAlg.normL2 (#bitPrec c) cbs)
    end

  fun normlp (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gv, pOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gp] =>
              (case gp of
                   PariGen.GInf _ => (a, NONE)
                 | _ => (a, SOME (PariGen.toRealBall (c, gp))))
          | _ => argErr ("normlp", "expected (x) or (x, p)")
      val cbs = Vector.map (fn x => PariGen.toComplexBall (c, x)) (asVec "normlp" gv)
    in
      PariGen.GReal (BallLinAlg.normLp (#bitPrec c) (cbs, pOpt))
    end

  (* ---- Set and Vector utilities (15 functions) ---- *)

  fun setisset (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "setisset" xs of
        PariGen.GVec v =>
          let
            val n = Vector.length v
            fun check i =
              if i + 1 >= n then true
              else gCmp c (Vector.sub (v, i), Vector.sub (v, i + 1)) = LESS andalso check (i + 1)
          in
            boolToGen (check 0)
          end
      | _ => PariGen.GInt (IntInf.fromInt 0)

  fun setsearch (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, gx, flag) =
        case xs of
            [a, b] => (a, b, false)
          | [a, b, gf] => (a, b, asBoolFlag "setsearch" gf)
          | _ => argErr ("setsearch", "expected (S, x, [flag])")
      val v = asVec "setsearch" gs
      fun bsearch lo hi =
        if lo > hi then
          if flag then PariGen.GInt (IntInf.fromInt (lo + 1)) else PariGen.GInt (IntInf.fromInt 0)
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case gCmp c (gx, Vector.sub (v, mid)) of
                EQUAL => if flag then PariGen.GInt (IntInf.fromInt 0) else PariGen.GInt (IntInf.fromInt (mid + 1))
              | LESS => bsearch lo (mid - 1)
              | GREATER => bsearch (mid + 1) hi
          end
    in
      bsearch 0 (Vector.length v - 1)
    end

  fun setunion (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (ga, gb) = expect2 "setunion" xs
    in PariGen.GVec (Vector.fromList (sortDedup c (asVecList "setunion" ga @ asVecList "setunion" gb))) end

  fun setintersect (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "setintersect" xs
      val sa = sortDedup c (asVecList "setintersect" ga)
      val sb = sortDedup c (asVecList "setintersect" gb)
      fun merge [] _ acc = List.rev acc
        | merge _ [] acc = List.rev acc
        | merge (x :: xs0) (y :: ys0) acc =
            case gCmp c (x, y) of
                LESS => merge xs0 (y :: ys0) acc
              | GREATER => merge (x :: xs0) ys0 acc
              | EQUAL => merge xs0 ys0 (x :: acc)
    in
      PariGen.GVec (Vector.fromList (merge sa sb []))
    end

  fun setminus (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "setminus" xs
      val sa = sortDedup c (asVecList "setminus" ga)
      val sb = sortDedup c (asVecList "setminus" gb)
      fun diff [] _ acc = List.rev acc
        | diff xs0 [] acc = List.rev acc @ xs0
        | diff (x :: xs0) (y :: ys0) acc =
            case gCmp c (x, y) of
                LESS => diff xs0 (y :: ys0) (x :: acc)
              | GREATER => diff (x :: xs0) ys0 acc
              | EQUAL => diff xs0 ys0 acc
    in
      PariGen.GVec (Vector.fromList (diff sa sb []))
    end

  fun setdelta (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "setdelta" xs
    in
      setunion c [setminus c [ga, gb], setminus c [gb, ga]]
    end

  fun setbinop (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, ga, gb) =
        case xs of
            [f, a] => (asClosure "setbinop" f, a, a)
          | [f, a, b] => (asClosure "setbinop" f, a, b)
          | _ => argErr ("setbinop", "expected (f, X, [Y])")
      val xs0 = asVecList "setbinop" ga
      val ys0 = asVecList "setbinop" gb
      val vals = List.concat (List.map (fn x => List.map (fn y => gf (c, [x, y])) ys0) xs0)
    in
      PariGen.GVec (Vector.fromList (sortDedup c vals))
    end

  fun buildVecCmp (c : PariGen.ctx, oper : string, cmpOpt : PariGen.gen option)
      : PariGen.gen * PariGen.gen -> order =
    let
      fun cmpByKeyInf (kInf : IntInf.int) (a, b) =
        let
          val va = asVec oper a
          val vb = asVec oper b
          val minLen = IntInf.fromInt (Int.min (Vector.length va, Vector.length vb))
          val absK = IntInf.abs kInf
        in
          if absK = IntInf.fromInt 0 orelse IntInf.> (absK, minLen) then
            MathError.raiseError (MathError.Domain, "PariPart1." ^ oper, "sort key index out of bounds")
          else
            let
              val idx = IntInf.toInt absK - 1
              val ord = gCmp c (Vector.sub (va, idx), Vector.sub (vb, idx))
            in
              if IntInf.< (kInf, IntInf.fromInt 0) then
                (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
              else ord
            end
        end
      fun cmpByKeys [] _ = EQUAL
        | cmpByKeys (k :: ks) (a, b) =
            (case cmpByKeyInf k (a, b) of
                 EQUAL => cmpByKeys ks (a, b)
               | ord => ord)
    in
      case cmpOpt of
          NONE => (fn (a, b) => gCmp c (a, b))
        | SOME (PariGen.GClosure f) =>
            (fn (a, b) =>
               let val s = asSmallInt oper (f (c, [a, b]))
               in if s < 0 then LESS else if s > 0 then GREATER else EQUAL end)
        | SOME (PariGen.GInt kInf) =>
            if kInf = IntInf.fromInt 0 then (fn (a, b) => gCmp c (a, b)) else cmpByKeyInf kInf
        | SOME (PariGen.GVec kv) =>
            let val ks = List.map (asInt oper) (Vector.foldr op :: [] kv)
            in if List.null ks then (fn (a, b) => gCmp c (a, b)) else cmpByKeys ks end
        | SOME (PariGen.GVecSmall kv) =>
            let val ks = List.map IntInf.fromInt (Vector.foldr op :: [] kv)
            in if List.null ks then (fn (a, b) => gCmp c (a, b)) else cmpByKeys ks end
        | SOME _ => (fn (a, b) => gCmp c (a, b))
    end

  fun vecsort (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, cmpOpt, flag) =
        case xs of
            [a] => (a, NONE, 0)
          | [a, b] => (a, SOME b, 0)
          | [a, b, gf] => (a, SOME b, asSmallInt "vecsort" gf)
          | _ => argErr ("vecsort", "expected (x, [cmp], [flag])")
      val _ =
        if flag < 0 then MathError.raiseError (MathError.Domain, "PariPart1.vecsort", "flag must be >= 0") else ()
      val indirect = (flag mod 2) <> 0
      val desc = ((flag div 4) mod 2) <> 0
      val dedup = ((flag div 8) mod 2) <> 0
      val baseCmp = buildVecCmp (c, "vecsort", cmpOpt)
      fun cmpPair ((_, a), (_, b)) =
        let val ord = baseCmp (a, b)
        in if desc then (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else ord end
      fun mergeSort [] = []
        | mergeSort [x] = [x]
        | mergeSort ls =
            let
              val mid = List.length ls div 2
              val left = List.take (ls, mid)
              val right = List.drop (ls, mid)
              fun merge [] ys = ys
                | merge xs0 [] = xs0
                | merge (x :: xs0) (y :: ys0) =
                    if cmpPair (x, y) = GREATER then y :: merge (x :: xs0) ys0
                    else x :: merge xs0 (y :: ys0)
            in
              merge (mergeSort left) (mergeSort right)
            end
      fun removeDups [] = []
        | removeDups [x] = [x]
        | removeDups (x :: y :: rest) =
            if cmpPair (x, y) = EQUAL then removeDups (x :: rest)
            else x :: removeDups (y :: rest)
      val elems = asVecList "vecsort" gx
      fun indexList _ [] acc = List.rev acc
        | indexList i (h :: t) acc = indexList (i + 1) t ((i, h) :: acc)
      val indexed = indexList 1 elems []
      val sorted0 = mergeSort indexed
      val sorted = if dedup then removeDups sorted0 else sorted0
    in
      if indirect then
        PariGen.GVecSmall (Vector.fromList (List.map #1 sorted))
      else
        let val vals = List.map #2 sorted
        in
          case gx of
              PariGen.GCol _ => PariGen.GCol (Vector.fromList vals)
            | PariGen.GVecSmall _ => PariGen.GVecSmall (Vector.fromList (List.map (asSmallInt "vecsort") vals))
            | _ => PariGen.GVec (Vector.fromList vals)
        end
    end

  fun vecsearch (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gv, gx, cmpOpt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, cmpG] => (a, b, SOME cmpG)
          | _ => argErr ("vecsearch", "expected (v, x, [cmp])")
      val v = asVec "vecsearch" gv
      val cmpFn = buildVecCmp (c, "vecsearch", cmpOpt)
      fun find i =
        if i >= Vector.length v then PariGen.GInt (IntInf.fromInt 0)
        else if cmpFn (Vector.sub (v, i), gx) = EQUAL then PariGen.GInt (IntInf.fromInt (i + 1))
        else find (i + 1)
    in
      find 0
    end

  fun vecextract (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      fun checkIdx (i : int, maxLen : int) : int =
        if i < 1 orelse i > maxLen then
          MathError.raiseError (MathError.Domain, "PariPart1.vecextract", "index out of bounds")
        else i
      fun trimStr s =
        let
          val n = String.size s
          fun skipL i = if i < n andalso Char.isSpace (String.sub (s, i)) then skipL (i + 1) else i
          fun skipR i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then skipR (i - 1) else i
          val l = skipL 0
          val r = skipR n
        in
          if l >= r then "" else String.substring (s, l, r - l)
        end
      fun parseRangeBound (tok : string, defaultVal : int, maxLen : int) : int =
        let val t = trimStr tok
        in
          if t = "" then defaultVal
          else
            let
              val raw =
                case IntInf.fromString t of
                    SOME k =>
                      (IntInf.toInt k handle Overflow =>
                        MathError.raiseError (MathError.Domain, "PariPart1.vecextract", "index out of bounds"))
                  | NONE => argErr ("vecextract", "invalid range bound: " ^ tok)
              val resolved = if raw < 0 then maxLen + 1 + raw else raw
            in
              checkIdx (resolved, maxLen)
            end
        end
      fun parseStrMask (s0 : string, maxLen : int) : int list =
        let
          val s = trimStr s0
          val n = String.size s
          fun findDots i =
            if i + 1 >= n then NONE
            else if String.sub (s, i) = #"." andalso String.sub (s, i + 1) = #"." then SOME i
            else findDots (i + 1)
        in
          if s = "" then []
          else
            case findDots 0 of
                SOME pos =>
                  let
                    val loStr = String.substring (s, 0, pos)
                    val hiStr = String.substring (s, pos + 2, n - pos - 2)
                    val a = parseRangeBound (loStr, 1, maxLen)
                    val b = parseRangeBound (hiStr, maxLen, maxLen)
                    fun buildStep (cur, step, stop, acc) =
                      if (step > 0 andalso cur > stop) orelse (step < 0 andalso cur < stop) then List.rev acc
                      else buildStep (cur + step, step, stop, cur :: acc)
                  in
                    if a <= b then buildStep (a, 1, b, [])
                    else buildStep (a, ~1, b, [])
                  end
              | NONE => [parseRangeBound (s, 1, maxLen)]
        end
      fun parseMask (PariGen.GInt m) maxLen =
            if IntInf.< (m, IntInf.fromInt 0) then
              MathError.raiseError (MathError.Domain, "PariPart1.vecextract", "negative bitmask")
            else
              let
                fun loop i bit acc =
                  if i > maxLen orelse IntInf.> (bit, m) then List.rev acc
                  else if IntInf.andb (m, bit) <> IntInf.fromInt 0 then loop (i + 1) (IntInf.<< (bit, 0w1)) (i :: acc)
                  else loop (i + 1) (IntInf.<< (bit, 0w1)) acc
              in
                loop 1 (IntInf.fromInt 1) []
              end
        | parseMask (PariGen.GVec v) maxLen =
            List.map (fn g => checkIdx (asSmallInt "vecextract" g, maxLen)) (Vector.foldr op :: [] v)
        | parseMask (PariGen.GCol v) maxLen =
            List.map (fn g => checkIdx (asSmallInt "vecextract" g, maxLen)) (Vector.foldr op :: [] v)
        | parseMask (PariGen.GVecSmall v) maxLen =
            List.map (fn i => checkIdx (i, maxLen)) (Vector.foldr op :: [] v)
        | parseMask (PariGen.GStr s) maxLen = parseStrMask (s, maxLen)
        | parseMask _ _ = argErr ("vecextract", "expected integer bitmask, index vector, or range string")
    in
      case xs of
          [PariGen.GVec v, gm] =>
            let val idxs = parseMask gm (Vector.length v)
            in PariGen.GVec (Vector.fromList (List.map (fn i => Vector.sub (v, i - 1)) idxs)) end
        | [PariGen.GCol v, gm] =>
            let val idxs = parseMask gm (Vector.length v)
            in PariGen.GCol (Vector.fromList (List.map (fn i => Vector.sub (v, i - 1)) idxs)) end
        | [PariGen.GVecSmall v, gm] =>
            let val idxs = parseMask gm (Vector.length v)
            in PariGen.GVecSmall (Vector.fromList (List.map (fn i => Vector.sub (v, i - 1)) idxs)) end
        | [PariGen.GMat m, gc] =>
            let
              val (nr, nc) = matDims ("vecextract", m)
              val cIdxs = parseMask gc nc
            in
              if List.null cIdxs orelse nr = 0 then PariGen.GMat (Vector.fromList [])
              else
                PariGen.GMat (Vector.tabulate (nr, fn r =>
                  let val row = Vector.sub (m, r)
                  in Vector.fromList (List.map (fn c0 => Vector.sub (row, c0 - 1)) cIdxs) end))
            end
        | [PariGen.GMat m, gr, gc] =>
            let
              val (nr, nc) = matDims ("vecextract", m)
              val rIdxs = parseMask gr nr
              val cIdxs = parseMask gc nc
            in
              if List.null rIdxs orelse List.null cIdxs then PariGen.GMat (Vector.fromList [])
              else
                PariGen.GMat (Vector.fromList (List.map (fn r =>
                  let val row = Vector.sub (m, r - 1)
                  in Vector.fromList (List.map (fn c0 => Vector.sub (row, c0 - 1)) cIdxs) end) rIdxs))
            end
        | _ => argErr ("vecextract", "expected (x, y) or (M, y, z)")
    end

  fun vecsum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val vs = asVecList "vecsum" (expect1 "vecsum" xs)
    in
      List.foldl (fn (x, acc) => gAdd c (acc, x)) (PariGen.GInt (IntInf.fromInt 0)) vs
    end

  fun vecprod (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val vs = asVecList "vecprod" (expect1 "vecprod" xs)
    in
      List.foldl (fn (x, acc) => gMul c (acc, x)) (PariGen.GInt (IntInf.fromInt 1)) vs
    end

  (* ---- Sums, Products, and Certified Numerical Analysis (39 functions) ---- *)

  fun sum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (lo, hi, f, init) =
        case xs of
            [ga, gb, gf] => (asInt "sum" ga, asInt "sum" gb, asClosure "sum" gf, PariGen.GInt (IntInf.fromInt 0))
          | [ga, gb, gf, gx0] => (asInt "sum" ga, asInt "sum" gb, asClosure "sum" gf, gx0)
          | _ => argErr ("sum", "expected (a, b, f, [x0])")
      val _ =
        if IntInf.<= (lo, hi) then
          let val cnt = IntInf.+ (IntInf.- (hi, lo), IntInf.fromInt 1)
          in
            if IntInf.> (cnt, IntInf.fromInt (#maxIters (#budget c))) then
              MathError.raiseError (MathError.Budget, "PariPart1.sum", "summation range exceeds iteration budget")
            else ()
          end
        else ()
      fun loop k acc =
        if IntInf.> (k, hi) then acc
        else loop (IntInf.+ (k, IntInf.fromInt 1)) (gAdd c (acc, f (c, [PariGen.GInt k])))
    in
      loop lo init
    end

  fun prod (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (lo, hi, f, init) =
        case xs of
            [ga, gb, gf] => (asInt "prod" ga, asInt "prod" gb, asClosure "prod" gf, PariGen.GInt (IntInf.fromInt 1))
          | [ga, gb, gf, gx0] => (asInt "prod" ga, asInt "prod" gb, asClosure "prod" gf, gx0)
          | _ => argErr ("prod", "expected (a, b, f, [x0])")
      val _ =
        if IntInf.<= (lo, hi) then
          let val cnt = IntInf.+ (IntInf.- (hi, lo), IntInf.fromInt 1)
          in
            if IntInf.> (cnt, IntInf.fromInt (#maxIters (#budget c))) then
              MathError.raiseError (MathError.Budget, "PariPart1.prod", "product range exceeds iteration budget")
            else ()
          end
        else ()
      fun loop k acc =
        if IntInf.> (k, hi) then acc
        else loop (IntInf.+ (k, IntInf.fromInt 1)) (gMul c (acc, f (c, [PariGen.GInt k])))
    in
      loop lo init
    end

  fun sumdiv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gf) = expect2 "sumdiv" xs
      val f = asClosure "sumdiv" gf
    in
      ArithFn.sumDiv (genRingCtx c) (asInt "sumdiv" gn, fn d => f (c, [PariGen.GInt d]))
    end

  fun sumdivmult (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gf) = expect2 "sumdivmult" xs
      val f = asClosure "sumdivmult" gf
    in
      ArithFn.sumDivMult (genRingCtx c)
        (asInt "sumdivmult" gn, fn (p, e) =>
          f (c, [PariGen.GInt (RingCtx.pow RingCtx.intRingCtx (p, IntInf.fromInt e))]))
    end

  fun intnuminit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, mOpt) =
        case xs of
            [a, b] => (a, b, NONE)
          | [a, b, gm] => (a, b, SOME (asSmallInt "intnuminit" gm))
          | _ => argErr ("intnuminit", "expected (a, b) or (a, b, m)")
    in
      PariGen.GIntNumTab (BallAnalysis.intNumInit (#bitPrec c)
        (asRealEndpoint c "intnuminit" ga, asRealEndpoint c "intnuminit" gb, mOpt))
    end

  fun intnum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gf, tabArgOpt) =
        case xs of
            [a, b, f] => (a, b, asClosure "intnum" f, NONE)
          | [a, b, f, t] => (a, b, asClosure "intnum" f, SOME t)
          | _ => argErr ("intnum", "expected (a, b, f, [tab])")
      val epA = asRealEndpoint c "intnum" ga
      val epB = asRealEndpoint c "intnum" gb
      val tabOpt =
        case tabArgOpt of
            NONE => NONE
          | SOME (PariGen.GIntNumTab tab) => SOME tab
          | SOME (gm as PariGen.GInt _) =>
              SOME (BallAnalysis.intNumInit (#bitPrec c) (epA, epB, SOME (asSmallInt "intnum" gm)))
          | SOME _ => argErr ("intnum", "expected intnuminit table or integer m")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.intNum (#bitPrec c) (fnCb, epA, epB, tabOpt)
    in
      cballToGen value
    end

  fun intnumgaussinit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val nOpt = case xs of [] => NONE | [gn] => SOME (asSmallInt "intnumgaussinit" gn)
                          | _ => argErr ("intnumgaussinit", "expected () or (n)")
    in
      PariGen.GGaussTab (BallAnalysis.intNumGaussInit (#bitPrec c) nOpt)
    end

  fun intnumgauss (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gf, tabArgOpt) =
        case xs of
            [a, b, f] => (a, b, asClosure "intnumgauss" f, NONE)
          | [a, b, f, t] => (a, b, asClosure "intnumgauss" f, SOME t)
          | _ => argErr ("intnumgauss", "expected (a, b, f, [tab])")
      val tabOpt =
        case tabArgOpt of
            NONE => NONE
          | SOME (PariGen.GGaussTab tab) => SOME tab
          | SOME (gn as PariGen.GInt _) =>
              SOME (BallAnalysis.intNumGaussInit (#bitPrec c) (SOME (asSmallInt "intnumgauss" gn)))
          | SOME _ => argErr ("intnumgauss", "expected intnumgaussinit table or integer n")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.intNumGauss (#bitPrec c)
        (fnCb, PariGen.toComplexBall (c, ga), PariGen.toComplexBall (c, gb), tabOpt)
    in
      cballToGen value
    end

  fun intcirc (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gr, gf, tabOpt) =
        case xs of
            [a, r, f] => (a, r, asClosure "intcirc" f, NONE)
          | [a, r, f, PariGen.GIntNumTab tab] => (a, r, asClosure "intcirc" f, SOME tab)
          | _ => argErr ("intcirc", "expected (a, R, f, [tab])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.intCirc (#bitPrec c)
        (fnCb, PariGen.toComplexBall (c, ga), PariGen.toRealBall (c, gr), tabOpt)
    in
      cballToGen value
    end

  fun intfuncinit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gf, tabOpt) =
        case xs of
            [a, b, f] => (a, b, asClosure "intfuncinit" f, NONE)
          | [a, b, f, PariGen.GIntNumTab tab] => (a, b, asClosure "intfuncinit" f, SOME tab)
          | _ => argErr ("intfuncinit", "expected (a, b, f, [tab])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
    in
      PariGen.GIntFuncTab (BallAnalysis.intFuncInit (#bitPrec c)
        (fnCb, asRealEndpoint c "intfuncinit" ga, asRealEndpoint c "intfuncinit" gb, tabOpt))
    end

  fun intnumosc (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf, gp) = expect3 "intnumosc" xs
      val f = asClosure "intnumosc" gf
      val ph = asClosure "intnumosc" gp
      fun fnRb func prec x =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toRealBall (c2, func (c2, [PariGen.GReal x])) end
      val {value, ...} = BallAnalysis.intNumOsc (#bitPrec c)
        (fnRb f, PariGen.toRealBall (c, ga), fnRb ph)
    in
      PariGen.GReal value
    end

  fun intnumromb (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gf) =
        case xs of
            [a, b, f] => (a, b, asClosure "intnumromb" f)
          | [a, b, f, _] => (a, b, asClosure "intnumromb" f)
          | _ => argErr ("intnumromb", "expected (a, b, f, [flag])")
      fun fnRb prec x =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toRealBall (c2, gf (c2, [PariGen.GReal x])) end
      val {value, ...} = BallAnalysis.intNumRomb (#bitPrec c)
        (fnRb, PariGen.toRealBall (c, ga), PariGen.toRealBall (c, gb))
    in
      PariGen.GReal value
    end

  fun sumalt (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf) =
        case xs of
            [a, f] => (asInt "sumalt" a, asClosure "sumalt" f)
          | [a, f, _] => (asInt "sumalt" a, asClosure "sumalt" f)
          | _ => argErr ("sumalt", "expected (a, f, [flag])")
      fun fnCb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.sumAlt (#bitPrec c) (fnCb, ga)
    in
      cballToGen value
    end

  fun sumpos (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf) =
        case xs of
            [a, f] => (asInt "sumpos" a, asClosure "sumpos" f)
          | [a, f, _] => (asInt "sumpos" a, asClosure "sumpos" f)
          | _ => argErr ("sumpos", "expected (a, f, [flag])")
      fun fnRb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toRealBall (c2, gf (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.sumPos (#bitPrec c) (fnRb, ga)
    in
      PariGen.GReal value
    end

  fun suminf (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf) = expect2 "suminf" xs
      val f = asClosure "suminf" gf
      fun fnCb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, f (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.sumInf (#bitPrec c) (fnCb, asInt "suminf" ga)
    in
      cballToGen value
    end

  fun sumnuminit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val asympOpt = case xs of [] => NONE | [ga] => SOME (PariGen.toRealBall (c, ga))
                              | _ => argErr ("sumnuminit", "expected () or (asymp)")
    in
      PariGen.GSumNumTab (BallAnalysis.sumNumInit (#bitPrec c) asympOpt)
    end

  fun sumnum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf, tabOpt) =
        case xs of
            [a, f] => (asInt "sumnum" a, asClosure "sumnum" f, NONE)
          | [a, f, PariGen.GSumNumTab tab] => (asInt "sumnum" a, asClosure "sumnum" f, SOME tab)
          | _ => argErr ("sumnum", "expected (a, f, [tab])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.sumNum (#bitPrec c) (fnCb, ga, tabOpt)
    in
      cballToGen value
    end

  fun sumnumapinit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val asympOpt = case xs of [] => NONE | [ga] => SOME (PariGen.toRealBall (c, ga))
                              | _ => argErr ("sumnumapinit", "expected () or (asymp)")
    in
      PariGen.GSumNumTab (BallAnalysis.sumNumApInit (#bitPrec c) asympOpt)
    end

  fun sumnumap (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf, tabOpt) =
        case xs of
            [a, f] => (asInt "sumnumap" a, asClosure "sumnumap" f, NONE)
          | [a, f, PariGen.GSumNumTab tab] => (asInt "sumnumap" a, asClosure "sumnumap" f, SOME tab)
          | _ => argErr ("sumnumap", "expected (a, f, [tab])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.sumNumAp (#bitPrec c) (fnCb, ga, tabOpt)
    in
      cballToGen value
    end

  fun sumnumlagrangeinit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val asympOpt = case xs of [] => NONE | [ga] => SOME (PariGen.toRealBall (c, ga))
                              | _ => argErr ("sumnumlagrangeinit", "expected () or (asymp)")
    in
      PariGen.GSumNumTab (BallAnalysis.sumNumLagrangeInit (#bitPrec c) asympOpt)
    end

  fun sumnumlagrange (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf, tabOpt) =
        case xs of
            [a, f] => (asInt "sumnumlagrange" a, asClosure "sumnumlagrange" f, NONE)
          | [a, f, PariGen.GSumNumTab tab] => (asInt "sumnumlagrange" a, asClosure "sumnumlagrange" f, SOME tab)
          | _ => argErr ("sumnumlagrange", "expected (a, f, [tab])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.sumNumLagrange (#bitPrec c) (fnCb, ga, tabOpt)
    in
      cballToGen value
    end

  fun sumnummonieninit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val asympOpt = case xs of [] => NONE | [ga] => SOME (PariGen.toRealBall (c, ga))
                              | _ => argErr ("sumnummonieninit", "expected () or (asymp)")
    in
      PariGen.GSumNumTab (BallAnalysis.sumNumMonienInit (#bitPrec c) asympOpt)
    end

  fun sumnummonien (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf, tabOpt) =
        case xs of
            [a, f] => (asInt "sumnummonien" a, asClosure "sumnummonien" f, NONE)
          | [a, f, PariGen.GSumNumTab tab] => (asInt "sumnummonien" a, asClosure "sumnummonien" f, SOME tab)
          | _ => argErr ("sumnummonien", "expected (a, f, [tab])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.sumNumMonien (#bitPrec c) (fnCb, ga, tabOpt)
    in
      cballToGen value
    end

  fun sumnumsidi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf) = expect2 "sumnumsidi" xs
      val f = asClosure "sumnumsidi" gf
      fun fnCb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, f (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.sumNumSidi (#bitPrec c) (fnCb, asInt "sumnumsidi" ga)
    in
      cballToGen value
    end

  fun extractRatFuncVectors (oper : string) (g : PariGen.gen) : Rational.t vector * Rational.t vector =
    case g of
        PariGen.GRFrac (_, num, den) =>
          (RatPoly.toCoeffs (#2 (genToRatPoly oper num)),
           RatPoly.toCoeffs (#2 (genToRatPoly oper den)))
      | _ => (RatPoly.toCoeffs (#2 (genToRatPoly oper g)), Vector.fromList [Rational.one])

  fun sumnumrat (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, ga) = expect2 "sumnumrat" xs
      val (numC, denC) = extractRatFuncVectors "sumnumrat" gf
    in
      cballToGen (BallAnalysis.sumNumRat (#bitPrec c) (numC, denC, asInt "sumnumrat" ga))
    end

  fun substPowerInRatVec (b : MathBudget.t, oper : string, cs : Rational.t vector, s : int) : Rational.t vector =
    if s <= 0 then MathError.raiseError (MathError.Domain, "PariPart1." ^ oper, "exponent s must be >= 1")
    else if s = 1 orelse Vector.length cs <= 1 then cs
    else
      let
        val deg = Vector.length cs - 1
        val maxD = #maxDegree b
        val _ =
          if s > maxD orelse deg > maxD div s then
            MathError.raiseError (MathError.Budget, "PariPart1." ^ oper, "composed polynomial degree exceeds budget")
          else MathBudget.checkDegree (b, "PariPart1." ^ oper, deg * s)
      in
        Vector.tabulate (deg * s + 1, fn i =>
          if i mod s = 0 then Vector.sub (cs, i div s) else Rational.zero)
      end

  fun sumeulerrat (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, sExp, aStart) =
        case xs of
            [f] => (f, 1, IntInf.fromInt 2)
          | [f, gs] => (f, asSmallInt "sumeulerrat" gs, IntInf.fromInt 2)
          | [f, gs, ga] => (f, asSmallInt "sumeulerrat" gs, asInt "sumeulerrat" ga)
          | _ => argErr ("sumeulerrat", "expected (F, [s], [a])")
      val (numC, denC) = extractRatFuncVectors "sumeulerrat" gf
      val numS = substPowerInRatVec (#budget c, "sumeulerrat", numC, sExp)
      val denS = substPowerInRatVec (#budget c, "sumeulerrat", denC, sExp)
    in
      PariGen.GReal (BallAnalysis.sumEulerRat (#bitPrec c) (numS, denS, aStart))
    end

  fun prodinf (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gf, flag) =
        case xs of
            [a, f] => (a, f, 0)
          | [a, f, fl] => (a, f, asSmallInt "prodinf" fl)
          | _ => argErr ("prodinf", "expected (a, expr, [flag])")
      val f = asClosure "prodinf" gf
      fun fnCb prec k =
        let
          val c2 = PariGen.withBitPrec (c, prec)
          val v = PariGen.toComplexBall (c2, f (c2, [PariGen.GInt k]))
        in
          if flag = 0 then ComplexBall.sub prec (v, ComplexBall.one)
          else v
        end
      val {value, ...} = BallAnalysis.prodInf (#bitPrec c) (fnCb, asInt "prodinf" ga)
    in
      cballToGen value
    end

  fun prodeuler (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gf) = expect3 "prodeuler" xs
      val f = asClosure "prodeuler" gf
      fun fnCb prec p =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, f (c2, [PariGen.GInt p])) end
    in
      cballToGen (BallAnalysis.prodEuler (#bitPrec c) (fnCb, asInt "prodeuler" ga, asInt "prodeuler" gb))
    end

  fun prodeulerrat (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, sExp, aStart) =
        case xs of
            [f] => (f, 1, IntInf.fromInt 2)
          | [f, gs] => (f, asSmallInt "prodeulerrat" gs, IntInf.fromInt 2)
          | [f, gs, ga] => (f, asSmallInt "prodeulerrat" gs, asInt "prodeulerrat" ga)
          | _ => argErr ("prodeulerrat", "expected (F, [s], [a])")
      val (numC, denC) = extractRatFuncVectors "prodeulerrat" gf
      val numS = substPowerInRatVec (#budget c, "prodeulerrat", numC, sExp)
      val denS = substPowerInRatVec (#budget c, "prodeulerrat", denC, sExp)
    in
      PariGen.GReal (BallAnalysis.prodEulerRat (#bitPrec c) (numS, denS, aStart))
    end

  fun prodnumrat (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, ga) = expect2 "prodnumrat" xs
      val (numC, denC) = extractRatFuncVectors "prodnumrat" gf
    in
      cballToGen (BallAnalysis.prodNumRat (#bitPrec c) (numC, denC, asInt "prodnumrat" ga))
    end

  fun limitnum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, aOpt) =
        case xs of
            [f] => (asClosure "limitnum" f, NONE)
          | [f, ga] => (asClosure "limitnum" f, SOME (PariGen.toRealBall (c, ga)))
          | _ => argErr ("limitnum", "expected (f) or (f, alpha)")
      fun fnCb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.limitNum (#bitPrec c) (fnCb, aOpt)
    in
      cballToGen value
    end

  fun asympnum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, aOpt) =
        case xs of
            [f] => (asClosure "asympnum" f, NONE)
          | [f, ga] => (asClosure "asympnum" f, SOME (PariGen.toRealBall (c, ga)))
          | _ => argErr ("asympnum", "expected (f) or (f, alpha)")
      fun fnRb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toRealBall (c2, gf (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.asympNum (#bitPrec c) (fnRb, aOpt)
    in
      PariGen.GVec (Vector.fromList (List.map ratToGen value))
    end

  fun asympnumraw (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, gn, aOpt) =
        case xs of
            [f, n] => (asClosure "asympnumraw" f, PariGen.toComplexBall (c, n), NONE)
          | [f, n, ga] => (asClosure "asympnumraw" f, PariGen.toComplexBall (c, n), SOME (PariGen.toRealBall (c, ga)))
          | _ => argErr ("asympnumraw", "expected (f, N) or (f, N, alpha)")
      fun fnCb prec k =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [PariGen.GInt k])) end
      val {value, ...} = BallAnalysis.asympNumRaw (#bitPrec c) (fnCb, gn, aOpt)
    in
      PariGen.GVec (Vector.fromList (List.map cballToGen value))
    end

  fun derivnum (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, gz, ord) =
        case xs of
            [f, z] => (asClosure "derivnum" f, PariGen.toComplexBall (c, z), 1)
          | [f, z, gn] => (asClosure "derivnum" f, PariGen.toComplexBall (c, z), asSmallInt "derivnum" gn)
          | _ => argErr ("derivnum", "expected (f, x, [n])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value, ...} = BallAnalysis.derivNum (#bitPrec c) (fnCb, gz, ord)
    in
      cballToGen value
    end

  fun solve (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gf) = expect3 "solve" xs
      val f = asClosure "solve" gf
      fun fnRb prec x =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toRealBall (c2, f (c2, [PariGen.GReal x])) end
      val {value, ...} = BallAnalysis.solveReal (#bitPrec c) (fnRb, PariGen.toRealBall (c, ga), PariGen.toRealBall (c, gb))
    in
      PariGen.GReal value
    end

  fun solvestep (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb, gs, gf) =
        case xs of
            [a, b, s, f] => (a, b, s, asClosure "solvestep" f)
          | [a, b, s, f, _] => (a, b, s, asClosure "solvestep" f)
          | _ => argErr ("solvestep", "expected (a, b, step, f, [flag])")
      fun fnRb prec x =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toRealBall (c2, gf (c2, [PariGen.GReal x])) end
      val {value, ...} = BallAnalysis.solveStep (#bitPrec c)
        (fnRb, PariGen.toRealBall (c, ga), PariGen.toRealBall (c, gb), PariGen.toRealBall (c, gs))
    in
      case value of
          SOME r => PariGen.GReal r
        | NONE => PariGen.GVec (Vector.fromList [])
    end

  fun contfracinit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gv, limOpt) =
        case xs of
            [a] => (a, NONE)
          | [a, gl] => (a, SOME (asSmallInt "contfracinit" gl))
          | _ => argErr ("contfracinit", "expected (M) or (M, lim)")
      val terms = Vector.map (fn x => PariGen.toRealBall (c, x)) (asVec "contfracinit" gv)
    in
      PariGen.GCfTab (BallAnalysis.contFracInit (terms, limOpt))
    end

  fun contfraceval (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gt, gz, _) =
        case xs of
            [t, z] => (t, z, NONE)
          | [t, z, n] => (t, z, SOME (asSmallInt "contfraceval" n))
          | _ => argErr ("contfraceval", "expected (CF, x, [n])")
      val tab = case gt of PariGen.GCfTab tb => tb
                         | _ => BallAnalysis.contFracInit (Vector.map (fn x => PariGen.toRealBall (c, x)) (asVec "contfraceval" gt), NONE)
    in
      cballToGen (BallAnalysis.contFracEval (#bitPrec c) (tab, PariGen.toComplexBall (c, gz)))
    end

  fun laurentseries (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gf, gz, ord, vName) =
        case xs of
            [f] => (asClosure "laurentseries" f, ComplexBall.zero, #seriesPrec c, "x")
          | [f, gn] => (asClosure "laurentseries" f, ComplexBall.zero, asSmallInt "laurentseries" gn, "x")
          | [f, gn, PariGen.GPol (vn, _)] => (asClosure "laurentseries" f, ComplexBall.zero, asSmallInt "laurentseries" gn, vn)
          | [f, gn, PariGen.GStr vn] => (asClosure "laurentseries" f, ComplexBall.zero, asSmallInt "laurentseries" gn, vn)
          | [f, gn, gz0] => (asClosure "laurentseries" f, PariGen.toComplexBall (c, gz0), asSmallInt "laurentseries" gn, "x")
          | _ => argErr ("laurentseries", "expected (f, [n], [x])")
      fun fnCb prec z =
        let val c2 = PariGen.withBitPrec (c, prec)
        in PariGen.toComplexBall (c2, gf (c2, [cballToGen z])) end
      val {value = {valuation, coeffs}, ...} = BallAnalysis.laurentSeries (#bitPrec c) (fnCb, gz, ord)
      val (v2, cs2) = normalizeSerCoeffs (valuation, Vector.map cballToGen coeffs)
    in
      PariGen.GSer (vName, v2, cs2)
    end

  (* ---- Transcendental & Special Functions (75 functions) ---- *)

  fun Catalan (c : PariGen.ctx) (xs : args) : PariGen.gen =
    (expect0 "Catalan" xs; PariGen.GReal (RealConst.catalan (#bitPrec c)))

  fun Euler (c : PariGen.ctx) (xs : args) : PariGen.gen =
    (expect0 "Euler" xs; PariGen.GReal (RealConst.eulerGamma (#bitPrec c)))

  fun Pi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    (expect0 "Pi" xs; PariGen.GReal (RealConst.pi (#bitPrec c)))

  fun I (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    (expect0 "I" xs; PariGen.GComplex ComplexBall.i)

  fun abs (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "abs" xs of
        PariGen.GInt n => PariGen.GInt (IntInf.abs n)
      | PariGen.GFrac q => ratToGen (Rational.abs q)
      | PariGen.GReal x => PariGen.GReal (RealBall.abs x)
      | PariGen.GComplex z => PariGen.GReal (ComplexBall.abs (#bitPrec c) z)
      | PariGen.GInf _ => PariGen.GInf 1
      | PariGen.GVec v => PariGen.GVec (Vector.map (fn x => abs c [x]) v)
      | PariGen.GCol v => PariGen.GCol (Vector.map (fn x => abs c [x]) v)
      | PariGen.GMat m => PariGen.GMat (Vector.map (Vector.map (fn x => abs c [x])) m)
      | g => argErr ("abs", "unsupported type: " ^ PariGen.typeName g)

  fun arg (c : PariGen.ctx) (xs : args) : PariGen.gen =
    PariGen.GReal (ComplexBall.arg (#bitPrec c) (PariGen.toComplexBall (c, expect1 "arg" xs)))

  fun realOrComplex1 (c : PariGen.ctx) (oper : string)
                     (rFn : int -> RealBall.t -> RealBall.t)
                     (cFn : int -> ComplexBall.t -> ComplexBall.t)
                     (xs : args) : PariGen.gen =
    let
      val g = expect1 oper xs
      val p = #bitPrec c
    in
      if isNumericReal g then
        let val rb = rFn p (PariGen.toRealBall (c, g))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (cFn p (PariGen.toComplexBall (c, g)))
        end
      else cballToGen (cFn p (PariGen.toComplexBall (c, g)))
    end

  fun sqr (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "sqr" xs of
        PariGen.GInt n => PariGen.GInt (IntInf.* (n, n))
      | PariGen.GFrac q => ratToGen (Rational.* (q, q))
      | PariGen.GReal x => PariGen.GReal (RealBall.sqr (#bitPrec c) x)
      | PariGen.GComplex z => cballToGen (ComplexBall.sqr (#bitPrec c) z)
      | g => gMul c (g, g)

  fun sqrt (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "sqrt" xs of
        PariGen.GPadic (f, x) =>
          (case Padic.sqrtOpt (f, x) of
               SOME s => PariGen.GPadic (f, s)
             | NONE => argErr ("sqrt", "non-square in Q_p"))
      | PariGen.GSer (v, valn, cs) =>
          let
            val fctx = genFieldCtx c
            val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
            val res = PowerSeries.sqrt fctx s
            val rv = PowerSeries.valuation res
            val rp = PowerSeries.relPrec res
            val (v2, cs2) = normalizeSerCoeffs (rv, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (res, rv + i)))
          in
            PariGen.GSer (v, v2, cs2)
          end
      | g =>
          let
            val p = #bitPrec c
          in
            if isNumericReal g then
              let
                val x = PariGen.toRealBall (c, g)
              in
                if RealBall.isNonNegative x then PariGen.GReal (RealBall.sqrt p x)
                else cballToGen (ComplexBall.sqrt p (ComplexBall.fromRealBall x))
              end
            else cballToGen (ComplexBall.sqrt p (PariGen.toComplexBall (c, g)))
          end

  fun sqrtn (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, gn) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | _ => argErr ("sqrtn", "expected (x, n)")
      val n = asSmallInt "sqrtn" gn
      val _ =
        if n = 0 then MathError.raiseError (MathError.Domain, "PariPart1.sqrtn", "zero-th root is undefined") else ()
    in
      case gx of
          PariGen.GPadic (f, x) =>
            (case Padic.sqrtnOpt (f, x, n) of
                 SOME r => PariGen.GPadic (f, r)
               | NONE => argErr ("sqrtn", "no n-th root in Q_p"))
        | _ =>
            let val p = #bitPrec c
            in
              if isNumericReal gx andalso RealBall.isNonNegative (PariGen.toRealBall (c, gx)) andalso n >= 1 then
                PariGen.GReal (RealBall.rootN p (n, PariGen.toRealBall (c, gx)))
              else
                let val invN = ComplexBall.fromRational p (Rational.make (IntInf.fromInt 1, IntInf.fromInt n))
                in cballToGen (ComplexElem.pow p (PariGen.toComplexBall (c, gx), invN)) end
            end
    end

  fun exp (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "exp" xs of
        PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.exp (f, x))
      | PariGen.GSer (v, valn, cs) =>
          let
            val fctx = genFieldCtx c
            val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
            val res = PowerSeries.exp fctx s
            val rv = PowerSeries.valuation res
            val rp = PowerSeries.relPrec res
          in
            PariGen.GSer (v, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (res, rv + i)))
          end
      | g => realOrComplex1 c "exp" RealElem.exp ComplexElem.exp [g]

  fun expm1 (c : PariGen.ctx) (xs : args) : PariGen.gen =
    realOrComplex1 c "expm1" RealElem.expm1 ComplexElem.expm1 xs

  fun log (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "log" xs of
        PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.log (f, x))
      | PariGen.GSer (v, valn, cs) =>
          let
            val fctx = genFieldCtx c
            val s = PowerSeries.fromCoeffs (#ring fctx) {valuation = valn, coeffs = cs}
            val res = PowerSeries.log fctx s
            val rv = PowerSeries.valuation res
            val rp = PowerSeries.relPrec res
          in
            PariGen.GSer (v, rv, Vector.tabulate (rp, fn i => PowerSeries.coeff (#ring fctx) (res, rv + i)))
          end
      | g =>
          if isNumericReal g andalso RealBall.isPositive (PariGen.toRealBall (c, g)) then
            PariGen.GReal (RealElem.ln (#bitPrec c) (PariGen.toRealBall (c, g)))
          else cballToGen (ComplexElem.ln (#bitPrec c) (PariGen.toComplexBall (c, g)))

  fun log1p (c : PariGen.ctx) (xs : args) : PariGen.gen =
    realOrComplex1 c "log1p" RealElem.log1p ComplexElem.log1p xs

  fun agm (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gb) = expect2 "agm" xs
      val p = #bitPrec c
    in
      if isNumericReal ga andalso isNumericReal gb
         andalso RealBall.isNonNegative (PariGen.toRealBall (c, ga))
         andalso RealBall.isNonNegative (PariGen.toRealBall (c, gb)) then
        PariGen.GReal (RealElem.agm p (PariGen.toRealBall (c, ga), PariGen.toRealBall (c, gb)))
      else
        cballToGen (ComplexElem.agm p (PariGen.toComplexBall (c, ga), PariGen.toComplexBall (c, gb)))
    end

  fun sin (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "sin" RealElem.sin ComplexElem.sin xs
  fun cos (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "cos" RealElem.cos ComplexElem.cos xs
  fun tan (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "tan" RealElem.tan ComplexElem.tan xs
  fun cotan (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "cotan" RealElem.cot ComplexElem.cot xs
  fun sinc (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "sinc" RealElem.sinc ComplexElem.sinc xs
  fun asin (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "asin" RealElem.asin ComplexElem.asin xs
  fun acos (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "acos" RealElem.acos ComplexElem.acos xs
  fun atan (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "atan" RealElem.atan ComplexElem.atan xs
  fun sinh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "sinh" RealElem.sinh ComplexElem.sinh xs
  fun cosh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "cosh" RealElem.cosh ComplexElem.cosh xs
  fun tanh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "tanh" RealElem.tanh ComplexElem.tanh xs
  fun cotanh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "cotanh" RealElem.coth ComplexElem.coth xs
  fun asinh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "asinh" RealElem.asinh ComplexElem.asinh xs
  fun acosh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "acosh" RealElem.acosh ComplexElem.acosh xs
  fun atanh (c : PariGen.ctx) (xs : args) : PariGen.gen = realOrComplex1 c "atanh" RealElem.atanh ComplexElem.atanh xs

  fun airy (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val g = expect1 "airy" xs
      val p = #bitPrec c
    in
      if isNumericReal g then
        let val x = PariGen.toRealBall (c, g)
        in PariGen.GVec (Vector.fromList [
             PariGen.GReal (SpecialBall.airyAiReal p x),
             PariGen.GReal (SpecialBall.airyBiReal p x)])
        end
      else
        let val z = PariGen.toComplexBall (c, g)
        in PariGen.GVec (Vector.fromList [
             cballToGen (SpecialBall.airyAiComplex p z),
             cballToGen (SpecialBall.airyBiComplex p z)])
        end
    end

  fun besselDispatch (c : PariGen.ctx) (oper : string)
                     (rFn : int -> RealBall.t * RealBall.t -> RealBall.t)
                     (cFn : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t)
                     (xs : args) : PariGen.gen =
    let
      val (gnu, gx) = expect2 oper xs
      val p = #bitPrec c
    in
      if isNumericReal gnu andalso isNumericReal gx then
        let val rb = rFn p (PariGen.toRealBall (c, gnu), PariGen.toRealBall (c, gx))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (cFn p (PariGen.toComplexBall (c, gnu), PariGen.toComplexBall (c, gx)))
        end
      else cballToGen (cFn p (PariGen.toComplexBall (c, gnu), PariGen.toComplexBall (c, gx)))
    end

  fun besseli (c : PariGen.ctx) (xs : args) : PariGen.gen = besselDispatch c "besseli" SpecialBall.besselIReal SpecialBall.besselIComplex xs
  fun besselj (c : PariGen.ctx) (xs : args) : PariGen.gen = besselDispatch c "besselj" SpecialBall.besselJReal SpecialBall.besselJComplex xs
  fun besselk (c : PariGen.ctx) (xs : args) : PariGen.gen = besselDispatch c "besselk" SpecialBall.besselKReal SpecialBall.besselKComplex xs
  fun bessely (c : PariGen.ctx) (xs : args) : PariGen.gen = besselDispatch c "bessely" SpecialBall.besselYReal SpecialBall.besselYComplex xs
  fun besseln (c : PariGen.ctx) (xs : args) : PariGen.gen = besselDispatch c "besseln" SpecialBall.besselYReal SpecialBall.besselYComplex xs

  fun besselh1 (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gnu, gz) = expect2 "besselh1" xs
    in cballToGen (SpecialBall.besselH1 (#bitPrec c) (PariGen.toComplexBall (c, gnu), PariGen.toComplexBall (c, gz))) end

  fun besselh2 (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gnu, gz) = expect2 "besselh2" xs
    in cballToGen (SpecialBall.besselH2 (#bitPrec c) (PariGen.toComplexBall (c, gnu), PariGen.toComplexBall (c, gz))) end

  fun besseljh (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gn, gz) = expect2 "besseljh" xs
    in cballToGen (SpecialBall.besselJH (#bitPrec c) (asSmallInt "besseljh" gn, PariGen.toComplexBall (c, gz))) end

  fun besseljzero (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gnu, gk) =
        case xs of
            [a] => (a, 1)
          | [a, b] => (a, asSmallInt "besseljzero" b)
          | _ => argErr ("besseljzero", "expected (nu) or (nu, k)")
    in
      PariGen.GReal (SpecialBall.besselJZero (#bitPrec c) (PariGen.toRealBall (c, gnu), gk))
    end

  fun besselyzero (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gnu, gk) =
        case xs of
            [a] => (a, 1)
          | [a, b] => (a, asSmallInt "besselyzero" b)
          | _ => argErr ("besselyzero", "expected (nu) or (nu, k)")
    in
      PariGen.GReal (SpecialBall.besselYZero (#bitPrec c) (PariGen.toRealBall (c, gnu), gk))
    end

  fun dilog (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val g = expect1 "dilog" xs
      val p = #bitPrec c
    in
      if isNumericReal g then
        let val rb = SpecialBall.polylogReal p (RealBall.fromInt 2, PariGen.toRealBall (c, g))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (SpecialBall.polylogComplex p (ComplexBall.fromInt 2, PariGen.toComplexBall (c, g)))
        end
      else cballToGen (SpecialBall.polylogComplex p (ComplexBall.fromInt 2, PariGen.toComplexBall (c, g)))
    end

  fun eint1 (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gz] => cballToGen (SpecialBall.expIntE1 (#bitPrec c) (PariGen.toComplexBall (c, gz)))
      | [gz, gn] =>
          let
            val n = asSmallInt "eint1" gn
            val _ = checkBudgetCount (#budget c, "PariPart1.eint1", n)
            val p = #bitPrec c
            val z = PariGen.toComplexBall (c, gz)
          in
            PariGen.GVec (Vector.tabulate (n, fn k =>
              cballToGen (SpecialBall.expIntE1 p (ComplexBall.mul p (ComplexBall.fromInt (k + 1), z)))))
          end
      | _ => argErr ("eint1", "expected (x) or (x, n)")

  fun ellK (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val p = #bitPrec c
      val wp = p + 16
      val k = PariGen.toComplexBall (PariGen.withBitPrec (c, wp), expect1 "ellK" xs)
      val m = ComplexBall.sqr wp k
    in
      cballToGen (SpecialBall.ellipticK p m)
    end

  fun ellE (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val p = #bitPrec c
      val wp = p + 16
      val k = PariGen.toComplexBall (PariGen.withBitPrec (c, wp), expect1 "ellE" xs)
      val m = ComplexBall.sqr wp k
    in
      cballToGen (SpecialBall.ellipticE p m)
    end

  fun elljacobi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gz, gm) = expect2 "elljacobi" xs
      val p = #bitPrec c
      val {sn, cn, dn} = SpecialBall.ellJacobi p (PariGen.toComplexBall (c, gz), PariGen.toComplexBall (c, gm))
    in
      PariGen.GVec (Vector.fromList [cballToGen sn, cballToGen cn, cballToGen dn])
    end

  fun erfc (c : PariGen.ctx) (xs : args) : PariGen.gen =
    realOrComplex1 c "erfc" SpecialBall.erfcReal SpecialBall.erfcComplex xs

  fun eta (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, flag) =
        case xs of
            [a] => (a, 0)
          | [a, gf] => (a, asSmallInt "eta" gf)
          | _ => argErr ("eta", "expected (x) or (x, flag)")
      val p = #bitPrec c
    in
      if flag = 1 then
        cballToGen (SpecialBall.dedekindEta p (PariGen.toComplexBall (c, g)))
      else if flag = 0 then
        let
          val wp = p + 16
          val tau = PariGen.toComplexBall (PariGen.withBitPrec (c, wp), g)
          val eFull = SpecialBall.dedekindEta wp tau
          val negPiOver12 = RealBall.divide wp (RealBall.neg (RealConst.pi wp), RealBall.fromInt 12)
          val phase = ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.mulI (ComplexBall.fromRealBall negPiOver12), tau))
        in
          cballToGen (ComplexBall.mul p (eFull, phase))
        end
      else MathError.raiseError (MathError.Domain, "PariPart1.eta", "flag must be 0 or 1")
    end

  fun gamma (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "gamma" xs of
        PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.gamma (f, x))
      | g => realOrComplex1 c "gamma" SpecialBall.gammaReal SpecialBall.gammaComplex [g]

  fun lngamma (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case expect1 "lngamma" xs of
        PariGen.GPadic (f, x) => PariGen.GPadic (f, Padic.lnGamma (f, x))
      | g => realOrComplex1 c "lngamma" SpecialBall.lgammaReal SpecialBall.lgammaComplex [g]

  fun gammah (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val p = #bitPrec c
      val gx = expect1 "gammah" xs
      fun fallback () =
        realOrComplex1 c "gammah"
          (fn pr => fn x => SpecialBall.gammaReal pr (RealBall.add pr (x, RealBall.fromRational pr (Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)))))
          (fn pr => fn z => SpecialBall.gammaComplex pr (ComplexBall.add pr (z, ComplexBall.fromRational pr (Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)))))
          [gx]
    in
      case gx of
          PariGen.GInt n =>
            (case (SOME (IntInf.toInt n) handle Overflow => NONE) of
                 SOME k => PariGen.GReal (SpecialBall.gammaHalf p k)
               | NONE => fallback ())
        | _ => fallback ()
    end

  fun gammamellininvinit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gv, dOrd) =
        case xs of
            [a] => (a, 0)
          | [a, gm] => (a, asSmallInt "gammamellininvinit" gm)
          | _ => argErr ("gammamellininvinit", "expected (A) or (A, m)")
      val shifts = List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList "gammamellininvinit" gv)
    in
      PariGen.GGammaMellin (SpecialBall.gammaMellinInvInit (#bitPrec c) {gammaShifts = shifts, derivOrder = dOrd})
    end

  fun gammamellininv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gdat, gt, dOrd) =
        case xs of
            [a, t] => (a, t, 0)
          | [a, t, gm] => (a, t, asSmallInt "gammamellininv" gm)
          | _ => argErr ("gammamellininv", "expected (G, t, [m])")
      val tab =
        case gdat of
            PariGen.GGammaMellin d => d
          | _ =>
              let val shifts = List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList "gammamellininv" gdat)
              in SpecialBall.gammaMellinInvInit (#bitPrec c) {gammaShifts = shifts, derivOrder = dOrd} end
    in
      cballToGen (SpecialBall.gammaMellinInv (#bitPrec c) (tab, PariGen.toComplexBall (c, gt)))
    end

  fun gammamellininvasymp (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, gt, dOrd) =
        case xs of
            [a, t] => (a, t, 0)
          | [a, t, gm] => (a, t, asSmallInt "gammamellininvasymp" gm)
          | _ => argErr ("gammamellininvasymp", "expected (A, t, [m])")
      val shifts = List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList "gammamellininvasymp" ga)
    in
      cballToGen (SpecialBall.gammaMellinInvAsymp (#bitPrec c) (shifts, PariGen.toComplexBall (c, gt), dOrd))
    end

  fun hypergeom (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gn, gd, gz) = expect3 "hypergeom" xs
      val p = #bitPrec c
      val aList = List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList "hypergeom" gn)
      val bList = List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList "hypergeom" gd)
      val z = PariGen.toComplexBall (c, gz)
    in
      case (aList, bList) of
          ([], [b0]) => cballToGen (SpecialBall.hypergeom0F1 p (b0, z))
        | ([a0], [b0]) => cballToGen (SpecialBall.hypergeom1F1 p (a0, b0, z))
        | ([a0, a1], [b0]) => cballToGen (SpecialBall.hypergeom2F1 p (a0, a1, b0, z))
        | _ => cballToGen (SpecialBall.hypergeomPFQ p (aList, bList, z))
    end

  fun hyperu (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (ga, gb, gz) = expect3 "hyperu" xs
    in cballToGen (SpecialBall.hyperU (#bitPrec c)
        (PariGen.toComplexBall (c, ga), PariGen.toComplexBall (c, gb), PariGen.toComplexBall (c, gz)))
    end

  fun incgam (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, gx) =
        case xs of
            [a, b] => (a, b)
          | [a, b, _] => (a, b)
          | _ => argErr ("incgam", "expected (s, x, [g])")
      val p = #bitPrec c
    in
      if isNumericReal gs andalso isNumericReal gx then
        let val rb = SpecialBall.upperGammaReal p (PariGen.toRealBall (c, gs), PariGen.toRealBall (c, gx))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (SpecialBall.upperGammaComplex p (PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, gx)))
        end
      else cballToGen (SpecialBall.upperGammaComplex p (PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, gx)))
    end

  fun incgamc (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, gx) = expect2 "incgamc" xs
      val p = #bitPrec c
    in
      if isNumericReal gs andalso isNumericReal gx then
        let val rb = SpecialBall.lowerGammaReal p (PariGen.toRealBall (c, gs), PariGen.toRealBall (c, gx))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (SpecialBall.lowerGammaComplex p (PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, gx)))
        end
      else cballToGen (SpecialBall.lowerGammaComplex p (PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, gx)))
    end

  fun lambertw (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gy, branch) =
        case xs of
            [a] => (a, 0)
          | [a, gb] => (a, asSmallInt "lambertw" gb)
          | _ => argErr ("lambertw", "expected (y) or (y, k)")
      val p = #bitPrec c
    in
      if isNumericReal gy andalso (branch = 0 orelse branch = ~1) then
        let val rb = SpecialBall.lambertWReal p (branch, PariGen.toRealBall (c, gy))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (SpecialBall.lambertWComplex p (branch, PariGen.toComplexBall (c, gy)))
        end
      else cballToGen (SpecialBall.lambertWComplex p (branch, PariGen.toComplexBall (c, gy)))
    end

  fun lerchphi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gl, gs, ga) = expect3 "lerchphi" xs
    in cballToGen (SpecialBall.lerchPhi (#bitPrec c)
        (PariGen.toComplexBall (c, gl), PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, ga)))
    end

  fun lerchzeta (c : PariGen.ctx) (xs : args) : PariGen.gen =
    (* PARI/GP argument order is (s, a, lam); SpecialBall.lerchZeta takes (lam, s, a). *)
    let val (gs, ga, gl) = expect3 "lerchzeta" xs
    in cballToGen (SpecialBall.lerchZeta (#bitPrec c)
        (PariGen.toRealBall (c, gl), PariGen.toComplexBall (c, gs), PariGen.toRealBall (c, ga)))
    end

  fun polylog (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gm, gx) =
        case xs of
            [m, x] => (m, x)
          | [m, x, _] => (m, x)
          | _ => argErr ("polylog", "expected (m, x, [flag])")
      val p = #bitPrec c
    in
      if isNumericReal gm andalso isNumericReal gx then
        let val rb = SpecialBall.polylogReal p (PariGen.toRealBall (c, gm), PariGen.toRealBall (c, gx))
        in if RealBall.isFinite rb then PariGen.GReal rb
           else cballToGen (SpecialBall.polylogComplex p (PariGen.toComplexBall (c, gm), PariGen.toComplexBall (c, gx)))
        end
      else cballToGen (SpecialBall.polylogComplex p (PariGen.toComplexBall (c, gm), PariGen.toComplexBall (c, gx)))
    end

  fun polylogmult (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (sList, zList) =
        case xs of
            [gs] =>
              let val sl = List.map (asSmallInt "polylogmult") (asVecList "polylogmult" gs)
              in (sl, List.map (fn _ => ComplexBall.one) sl) end
          | [gs, gz] =>
              (List.map (asSmallInt "polylogmult") (asVecList "polylogmult" gs),
               List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList "polylogmult" gz))
          | _ => argErr ("polylogmult", "expected (s) or (s, z)")
    in
      cballToGen (SpecialBall.polylogMult (#bitPrec c) (sList, zList))
    end

  fun psi (c : PariGen.ctx) (xs : args) : PariGen.gen =
    realOrComplex1 c "psi" SpecialBall.digammaReal SpecialBall.digammaComplex xs

  fun rootsof1 (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val n = asSmallInt "rootsof1" (expect1 "rootsof1" xs)
      val _ =
        if n <= 0 then MathError.raiseError (MathError.Domain, "PariPart1.rootsof1", "n must be >= 1")
        else checkBudgetCount (#budget c, "PariPart1.rootsof1", n)
      val p = #bitPrec c
      val z1 = SpecialBall.rootsOf1 p n
    in
      PariGen.GCol (Vector.tabulate (n, fn k =>
        cballToGen (ComplexBall.powInt p (z1, IntInf.fromInt k))))
    end

  fun theta (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gq, gz) = expect2 "theta" xs
    in
      if isZeroGen gq then PariGen.GReal RealBall.zero
      else
        let
          val p = #bitPrec c
          val wp = p + 16
          val cW = PariGen.withBitPrec (c, wp)
          val q = PariGen.toComplexBall (cW, gq)
          val z = PariGen.toComplexBall (cW, gz)
          val piC = ComplexBall.fromRealBall (RealConst.pi wp)
          val iPi = ComplexBall.mulI piC
          val tau = ComplexBall.divide wp (ComplexElem.ln wp q, iPi)
          val w = ComplexBall.divide wp (z, piC)
          val {t1, ...} = SpecialBall.jacobiTheta p (w, tau)
        in
          cballToGen t1
        end
    end

  fun thetanullk (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let val (gq, gk) = expect2 "thetanullk" xs
    in cballToGen (SpecialBall.thetaNull (#bitPrec c) (PariGen.toComplexBall (c, gq), asSmallInt "thetanullk" gk)) end

  fun thetanull (c : PariGen.ctx) (xs : args) : PariGen.gen =
    case xs of
        [gq] => thetanullk c [gq, PariGen.GInt (IntInf.fromInt 1)]
      | [gq, gk] => thetanullk c [gq, gk]
      | _ => argErr ("thetanull", "expected (q) or (q, k)")

  fun weber (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gx, flag) =
        case xs of
            [x] => (x, 0)
          | [x, gf] => (x, asSmallInt "weber" gf)
          | _ => argErr ("weber", "expected (x) or (x, flag)")
    in
      cballToGen (SpecialBall.weber (#bitPrec c) (flag, PariGen.toComplexBall (c, gx)))
    end

  fun zeta (c : PariGen.ctx) (xs : args) : PariGen.gen =
    realOrComplex1 c "zeta" SpecialBall.zetaReal SpecialBall.zetaComplex xs

  fun zetahurwitz (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gs, gx, der) =
        case xs of
            [s, x] => (s, x, 0)
          | [s, x, gd] => (s, x, asSmallInt "zetahurwitz" gd)
          | _ => argErr ("zetahurwitz", "expected (s, x, [der])")
      val p = #bitPrec c
    in
      if der < 0 then
        MathError.raiseError (MathError.Domain, "PariPart1.zetahurwitz", "derivative order must be >= 0")
      else if der = 0 then
        if isNumericReal gs andalso isNumericReal gx then
          let val rb = SpecialBall.hurwitzZetaReal p (PariGen.toRealBall (c, gs), PariGen.toRealBall (c, gx))
          in if RealBall.isFinite rb then PariGen.GReal rb
             else cballToGen (SpecialBall.hurwitzZetaComplex p (PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, gx)))
          end
        else cballToGen (SpecialBall.hurwitzZetaComplex p (PariGen.toComplexBall (c, gs), PariGen.toComplexBall (c, gx)))
      else
        let
          fun fnCb prec sv =
            let val c2 = PariGen.withBitPrec (c, prec)
            in SpecialBall.hurwitzZetaComplex prec (sv, PariGen.toComplexBall (c2, gx)) end
          val {value, ...} = BallAnalysis.derivNum p (fnCb, PariGen.toComplexBall (c, gs), der)
        in
          cballToGen value
        end
    end

  fun zetamult (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gs = case xs of [s] => s | [s, _] => s | _ => argErr ("zetamult", "expected (s) or (s, t)")
      val sList = List.map (asSmallInt "zetamult") (asVecList "zetamult" gs)
    in
      PariGen.GReal (SpecialBall.zetaMult (#bitPrec c) sList)
    end

  fun zetamultall (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val k = case xs of [gk] => asSmallInt "zetamultall" gk
                       | [gk, _] => asSmallInt "zetamultall" gk
                       | _ => argErr ("zetamultall", "expected (k) or (k, flag)")
    in
      PariGen.GVec (Vector.map PariGen.GReal (SpecialBall.zetaMultAll (#bitPrec c) k))
    end

  fun zetamultconvert (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (ga, flag) =
        case xs of
            [a] => (a, 1)
          | [a, gf] => (a, asSmallInt "zetamultconvert" gf)
          | _ => argErr ("zetamultconvert", "expected (a) or (a, flag)")
      val sList = List.map (asSmallInt "zetamultconvert") (asVecList "zetamultconvert" ga)
    in
      PariGen.GVec (Vector.fromList (List.map (fn n => PariGen.GInt (IntInf.fromInt n))
                                     (SpecialBall.zetaMultConvert (sList, flag))))
    end

  fun zetamultdual (_ : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val sList = List.map (asSmallInt "zetamultdual") (asVecList "zetamultdual" (expect1 "zetamultdual" xs))
    in
      PariGen.GVec (Vector.fromList (List.map (fn n => PariGen.GInt (IntInf.fromInt n))
                                     (SpecialBall.zetaMultDual sList)))
    end

  (* ---- L functions (17 Wave-B LSeries functions) ---- *)

  fun asLData (oper : string) (g : PariGen.gen) : LSeries.ldata =
    case g of
        PariGen.GLData l => l
      | _ => argErr (oper, "expected L-series data (GLData)")

  fun defaultDomainBox (prec : int) (weight : int) : LSeries.domain_box = {
    center = RealBall.fromRational prec (Rational.make (IntInf.fromInt weight, IntInf.fromInt 2)),
    halfWidth = RealBall.fromInt 1,
    tMax = RealBall.fromInt 20,
    derivOrder = 0
  }

  fun parseDomainBox (c : PariGen.ctx) (oper : string) (weight : int) (g : PariGen.gen) (dOrd : int) : LSeries.domain_box =
    let val p = #bitPrec c
    in
      case g of
          PariGen.GVec v =>
            if Vector.length v = 3 then
              {center = PariGen.toRealBall (c, Vector.sub (v, 0)),
               halfWidth = PariGen.toRealBall (c, Vector.sub (v, 1)),
               tMax = PariGen.toRealBall (c, Vector.sub (v, 2)),
               derivOrder = dOrd}
            else if Vector.length v = 2 then
              {center = PariGen.toRealBall (c, Vector.sub (v, 0)),
               halfWidth = RealBall.zero,
               tMax = PariGen.toRealBall (c, Vector.sub (v, 1)),
               derivOrder = dOrd}
            else argErr (oper, "expected [center, halfWidth, tMax] or [center, tMax]")
        | _ =>
            {center = RealBall.fromRational p (Rational.make (IntInf.fromInt weight, IntInf.fromInt 2)),
             halfWidth = RealBall.zero,
             tMax = PariGen.toRealBall (c, g),
             derivOrder = dOrd}
    end

  fun lSpecFromGen (c : PariGen.ctx) (oper : string) (g : PariGen.gen) : LSeries.spec =
    let
      fun parsePoles (gp : PariGen.gen) : LSeries.polar_part list =
        if isZeroGen gp then []
        else
          let
            fun onePole item =
              case item of
                  PariGen.GVec pair =>
                    if Vector.length pair = 2 then
                      let
                        val pole = PariGen.toComplexBall (c, Vector.sub (pair, 0))
                        val pp =
                          case Vector.sub (pair, 1) of
                              PariGen.GVec pv => List.map (fn x => PariGen.toComplexBall (c, x)) (Vector.foldr op :: [] pv)
                            | x => [PariGen.toComplexBall (c, x)]
                      in
                        {pole = pole, principalPart = pp}
                      end
                    else argErr (oper, "expected [pole, principalPart] pair")
                | x => {pole = PariGen.toComplexBall (c, x), principalPart = [ComplexBall.one]}
          in
            case gp of
                PariGen.GVec pv => List.map onePole (Vector.foldr op :: [] pv)
              | x => [onePole x]
          end
    in
      case g of
          PariGen.GLData l => LSeries.specOf l
        | PariGen.GInt d =>
            let
              val r4 = IntInf.mod (d, IntInf.fromInt 4)
              val _ =
                if d = IntInf.fromInt 0 orelse (r4 <> IntInf.fromInt 0 andalso r4 <> IntInf.fromInt 1) then
                  MathError.raiseError (MathError.Domain, "PariPart1." ^ oper, "D must be a nonzero discriminant (D mod 4 in {0, 1})")
                else ()
            in
              if d = IntInf.fromInt 1 then
                {an = fn _ => fn n => Vector.tabulate (n, fn _ => ComplexBall.one),
                 dualAn = NONE,
                 gammaShifts = [ComplexBall.zero],
                 weight = 1,
                 conductor = RealBall.one,
                 rootNumber = SOME ComplexBall.one,
                 poles = [{pole = ComplexBall.one, principalPart = [ComplexBall.one]}]}
              else
                let
                  val absD = IntInf.abs d
                  val isOdd = if IntInf.< (d, IntInf.fromInt 0) then 1 else 0
                  fun dirAn _ n =
                    Vector.tabulate (n, fn i =>
                      ComplexBall.fromInt (ArithFn.kronecker (d, IntInf.fromInt (i + 1))))
                in
                  {an = dirAn,
                   dualAn = NONE,
                   gammaShifts = [ComplexBall.fromInt isOdd],
                   weight = 1,
                   conductor = RealBall.fromIntInf absD,
                   rootNumber = SOME ComplexBall.one,
                   poles = []}
                end
            end
        | PariGen.GVec v =>
            (case Vector.length v of
                 2 =>
                   (case Vector.sub (v, 0) of
                        PariGen.GZnStar grp =>
                          let
                            val chi = asZnChar oper (grp, Vector.sub (v, 1))
                            val (g0, chi0) = ZnStar.charToPrimitive (grp, chi)
                            val cond = ZnStar.modulus g0
                            val oddBit = if ZnStar.charIsOdd (g0, chi0) then 1 else 0
                            fun chiAn prec n =
                              Vector.tabulate (n, fn i => ZnStar.charEval prec (g0, chi0, IntInf.fromInt (i + 1)))
                          in
                            {an = chiAn,
                             dualAn = NONE,
                             gammaShifts = [ComplexBall.fromInt oddBit],
                             weight = 1,
                             conductor = RealBall.fromIntInf cond,
                             rootNumber = NONE,
                             poles = []}
                          end
                      | _ => argErr (oper, "invalid L-function vector descriptor"))
               | _ =>
                   if Vector.length v >= 4 then
                     let
                       val anClosure = asClosure oper (Vector.sub (v, 0))
                       val (vOff, dualOpt) =
                         if Vector.length v >= 6 then
                           (1, if isZeroGen (Vector.sub (v, 1)) then NONE
                               else let val df = asClosure oper (Vector.sub (v, 1))
                                    in SOME (fn pr => fn n =>
                                         let val c2 = PariGen.withBitPrec (c, pr)
                                             val res = df (c2, [PariGen.GInt (IntInf.fromInt n)])
                                         in Vector.map (fn x => PariGen.toComplexBall (c2, x)) (asVec oper res) end)
                                    end)
                         else (0, NONE)
                       val vIdx = 1 + vOff
                       val gammaVec = List.map (fn x => PariGen.toComplexBall (c, x)) (asVecList oper (Vector.sub (v, vIdx)))
                       val wt = asSmallInt oper (Vector.sub (v, vIdx + 1))
                       val cond = PariGen.toRealBall (c, Vector.sub (v, vIdx + 2))
                       val epsOpt =
                         if Vector.length v > vIdx + 3 andalso not (isZeroGen (Vector.sub (v, vIdx + 3))) then
                           SOME (PariGen.toComplexBall (c, Vector.sub (v, vIdx + 3)))
                         else NONE
                       val polesList =
                         if Vector.length v > vIdx + 4 then parsePoles (Vector.sub (v, vIdx + 4))
                         else []
                       fun anFn pr n =
                         let
                           val c2 = PariGen.withBitPrec (c, pr)
                           val res = anClosure (c2, [PariGen.GInt (IntInf.fromInt n)])
                         in
                           Vector.map (fn x => PariGen.toComplexBall (c2, x)) (asVec oper res)
                         end
                     in
                       {an = anFn,
                        dualAn = dualOpt,
                        gammaShifts = gammaVec,
                        weight = wt,
                        conductor = cond,
                        rootNumber = epsOpt,
                        poles = polesList}
                     end
                   else argErr (oper, "expected L-series vector of length >= 4"))
        | _ => argErr (oper, "unsupported L-series specification")
    end

  fun lfuncreate (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val g = expect1 "lfuncreate" xs
      val spec = lSpecFromGen c "lfuncreate" g
      val box = defaultDomainBox (#bitPrec c) (#weight spec)
    in
      PariGen.GLData (LSeries.init (#bitPrec c) (spec, box))
    end

  fun lfuninit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, gdom, dOrd) =
        case xs of
            [l, dom] => (l, dom, 0)
          | [l, dom, gd] => (l, dom, asSmallInt "lfuninit" gd)
          | _ => argErr ("lfuninit", "expected (L, dom, [der])")
      val spec = lSpecFromGen c "lfuninit" gl
      val box = parseDomainBox c "lfuninit" (#weight spec) gdom dOrd
    in
      PariGen.GLData (LSeries.init (#bitPrec c) (spec, box))
    end

  fun lfuncost (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, gdom, dOrd) =
        case xs of
            [l] => (l, PariGen.GInt (IntInf.fromInt 0), 0)
          | [l, dom] => (l, dom, 0)
          | [l, dom, gd] => (l, dom, asSmallInt "lfuncost" gd)
          | _ => argErr ("lfuncost", "expected (L, [dom], [der])")
      val spec = lSpecFromGen c "lfuncost" gl
      val box = case gdom of PariGen.GInt _ => defaultDomainBox (#bitPrec c) (#weight spec)
                           | _ => parseDomainBox c "lfuncost" (#weight spec) gdom dOrd
      val {terms, workBits} = LSeries.cost (#bitPrec c) (spec, box)
    in
      PariGen.GVec (Vector.fromList [PariGen.GInt (IntInf.fromInt terms), PariGen.GInt (IntInf.fromInt workBits)])
    end

  fun ensureLData (c : PariGen.ctx) (oper : string) (g : PariGen.gen) : LSeries.ldata =
    case g of
        PariGen.GLData l => l
      | _ =>
          let val spec = lSpecFromGen c oper g
          in LSeries.init (#bitPrec c) (spec, defaultDomainBox (#bitPrec c) (#weight spec)) end

  fun lfun (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, gs, dOrd) =
        case xs of
            [l, s] => (l, s, 0)
          | [l, s, gd] => (l, s, asSmallInt "lfun" gd)
          | _ => argErr ("lfun", "expected (L, s, [der])")
      val ld = ensureLData c "lfun" gl
      val {value, ...} = LSeries.eval (#bitPrec c) (ld, PariGen.toComplexBall (c, gs), dOrd)
    in
      cballToGen value
    end

  fun lfunlambda (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, gs, dOrd) =
        case xs of
            [l, s] => (l, s, 0)
          | [l, s, gd] => (l, s, asSmallInt "lfunlambda" gd)
          | _ => argErr ("lfunlambda", "expected (L, s, [der])")
      val ld = ensureLData c "lfunlambda" gl
      val {value, ...} = LSeries.lambda (#bitPrec c) (ld, PariGen.toComplexBall (c, gs), dOrd)
    in
      cballToGen value
    end

  fun lfunhardy (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, gt) = expect2 "lfunhardy" xs
      val ld = ensureLData c "lfunhardy" gl
      val {value, ...} = LSeries.hardy (#bitPrec c) (ld, PariGen.toRealBall (c, gt))
    in
      PariGen.GReal value
    end

  fun lfunorderzero (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, tolOpt) =
        case xs of
            [l] => (l, NONE)
          | [l, gm] => (l, SOME (asSmallInt "lfunorderzero" gm))
          | _ => argErr ("lfunorderzero", "expected (L) or (L, m)")
      val ld = ensureLData c "lfunorderzero" gl
      val {value = {order, ...}, ...} = LSeries.orderZero (#bitPrec c) (ld, tolOpt)
    in
      PariGen.GInt (IntInf.fromInt order)
    end

  fun lfunzeros (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, gh) =
        case xs of
            [l, h] => (l, h)
          | [l, h, _] => (l, h)
          | _ => argErr ("lfunzeros", "expected (L, lim)")
      val ld = ensureLData c "lfunzeros" gl
      val (tMin, tMax) =
        case gh of
            PariGen.GVec v =>
              if Vector.length v = 2 then (PariGen.toRealBall (c, Vector.sub (v, 0)), PariGen.toRealBall (c, Vector.sub (v, 1)))
              else argErr ("lfunzeros", "expected [tMin, tMax]")
          | _ => (RealBall.zero, PariGen.toRealBall (c, gh))
      val {value, ...} = LSeries.zeros (#bitPrec c) (ld, (tMin, tMax))
    in
      PariGen.GVec (Vector.fromList (List.map PariGen.GReal value))
    end

  fun lfuncheckfeq (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, tOpt) =
        case xs of
            [l] => (l, NONE)
          | [l, gt] => (l, SOME (PariGen.toRealBall (c, gt)))
          | _ => argErr ("lfuncheckfeq", "expected (L) or (L, t)")
      val ld = ensureLData c "lfuncheckfeq" gl
    in
      PariGen.GInt (IntInf.fromInt (LSeries.checkFeq (#bitPrec c) (ld, tOpt)))
    end

  fun lfunrootres (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val gl = expect1 "lfunrootres" xs
      val ld = ensureLData c "lfunrootres" gl
      val {value = {rootNumber, poles}, ...} = LSeries.rootRes (#bitPrec c) ld
      val polesVec = PariGen.GVec (Vector.fromList (List.map (fn {pole, principalPart} =>
        PariGen.GVec (Vector.fromList [cballToGen pole,
                                       PariGen.GVec (Vector.fromList (List.map cballToGen principalPart))])) poles))
    in
      PariGen.GVec (Vector.fromList [cballToGen rootNumber, polesVec])
    end

  fun lfunthetacost (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, tMin, dOrd) =
        case xs of
            [l] => (l, RealBall.one, 0)
          | [l, gt] => (l, PariGen.toRealBall (c, gt), 0)
          | [l, gt, gd] => (l, PariGen.toRealBall (c, gt), asSmallInt "lfunthetacost" gd)
          | _ => argErr ("lfunthetacost", "expected (L, [t0], [m])")
    in
      PariGen.GInt (IntInf.fromInt (LSeries.thetaCost (#bitPrec c) (lSpecFromGen c "lfunthetacost" gl, tMin, dOrd)))
    end

  fun lfunthetainit (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gl, tMin, dOrd) =
        case xs of
            [l] => (l, RealBall.one, 0)
          | [l, gt] => (l, PariGen.toRealBall (c, gt), 0)
          | [l, gt, gd] => (l, PariGen.toRealBall (c, gt), asSmallInt "lfunthetainit" gd)
          | _ => argErr ("lfunthetainit", "expected (L, [t0], [m])")
    in
      PariGen.GLTheta (LSeries.thetaInit (#bitPrec c) (lSpecFromGen c "lfunthetainit" gl, tMin, dOrd))
    end

  fun lfuntheta (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (gth, gt, dOrd) =
        case xs of
            [th, t] => (th, t, 0)
          | [th, t, gd] => (th, t, asSmallInt "lfuntheta" gd)
          | _ => argErr ("lfuntheta", "expected (data, t, [m])")
      val th =
        case gth of
            PariGen.GLTheta t0 => t0
          | _ => LSeries.thetaInit (#bitPrec c) (lSpecFromGen c "lfuntheta" gth, RealBall.one, dOrd)
      val {value, ...} = LSeries.theta (#bitPrec c) (th, PariGen.toComplexBall (c, gt), dOrd)
    in
      cballToGen value
    end

  fun lfunCtxWithOptPrec (c : PariGen.ctx, oper : string, bpOpt : PariGen.gen option) : PariGen.ctx =
    case bpOpt of
        NONE => c
      | SOME gbp =>
          let val bp = asSmallInt oper gbp
          in PariGen.withBitPrec (c, bp) end

  fun lfunmul (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g1, g2, cUse) =
        case xs of
            [a, b] => (a, b, c)
          | [a, b, bp] => (a, b, lfunCtxWithOptPrec (c, "lfunmul", SOME bp))
          | _ => argErr ("lfunmul", "expected (L1, L2, [bitprec])")
      val spec = LSeries.mul (lSpecFromGen cUse "lfunmul" g1, lSpecFromGen cUse "lfunmul" g2)
    in
      PariGen.GLData (LSeries.init (#bitPrec cUse) (spec, defaultDomainBox (#bitPrec cUse) (#weight spec)))
    end

  fun lfundiv (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g1, g2, cUse) =
        case xs of
            [a, b] => (a, b, c)
          | [a, b, bp] => (a, b, lfunCtxWithOptPrec (c, "lfundiv", SOME bp))
          | _ => argErr ("lfundiv", "expected (L1, L2, [bitprec])")
      val spec = LSeries.divL (lSpecFromGen cUse "lfundiv" g1, lSpecFromGen cUse "lfundiv" g2)
    in
      PariGen.GLData (LSeries.init (#bitPrec cUse) (spec, defaultDomainBox (#bitPrec cUse) (#weight spec)))
    end

  fun lfundual (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, cUse) =
        case xs of
            [a] => (a, c)
          | [a, bp] => (a, lfunCtxWithOptPrec (c, "lfundual", SOME bp))
          | _ => argErr ("lfundual", "expected (L, [bitprec])")
      val spec = LSeries.dual (lSpecFromGen cUse "lfundual" g)
    in
      PariGen.GLData (LSeries.init (#bitPrec cUse) (spec, defaultDomainBox (#bitPrec cUse) (#weight spec)))
    end

  fun lfunshift (c : PariGen.ctx) (xs : args) : PariGen.gen =
    let
      val (g, gd, cUse) =
        case xs of
            [a, d] => (a, d, c)
          | [a, d, bp] => (a, d, lfunCtxWithOptPrec (c, "lfunshift", SOME bp))
          | _ => argErr ("lfunshift", "expected (L, d, [bitprec])")
      val spec = LSeries.shift (lSpecFromGen cUse "lfunshift" g, asRat "lfunshift" gd)
    in
      PariGen.GLData (LSeries.init (#bitPrec cUse) (spec, defaultDomainBox (#bitPrec cUse) (#weight spec)))
    end
end
