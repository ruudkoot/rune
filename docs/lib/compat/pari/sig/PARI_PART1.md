# signature PARI_PART1

[PARI/GP Compatibility Facade](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PARI_PART1**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 518 of 518 entries documented |
| Tests | not listed |
| Source | [lib/compat/pari/pari\_part1.sml](../../../../../lib/compat/pari/pari_part1.sml) |

Parts: **1** &middot; [2](PARI_PART1-p1.md)

## Synopsis

```sml
signature PARI_PART1
structure PariPart1 :> PARI_PART1
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PariPart1`](../str/PariPart1.md) |  | [lib/compat/pari/pari\_part1.sml](../../../../../lib/compat/pari/pari_part1.sml) |

Wave-B shallow PARI/GP 2.19.1 compatibility implementation covering all
517 lower-domain mathematical GP functions over [`PariGen.ctx`](../sig/PARI_GEN.md#type-ctx) and [`PariGen.gen`](../sig/PARI_GEN.md#type-gen).

**Equivalents** PARI/GP `2.19.1` lower-domain mathematical API.

## Contents

[Combinatorics (21 functions)](#combinatorics-21-functions) &middot;
[Conversions (62 functions)](#conversions-62-functions) &middot;
[L functions (17 functions)](#l-functions-17-functions) &middot;
[Linear algebra (91 functions)](#linear-algebra-91-functions) &middot;
[Member functions (7 functions)](#member-functions-7-functions) &middot;
[Number fields (2 functions)](#number-fields-2-functions) &middot;
[Number theoretical (67 functions)](#number-theoretical-67-functions) &middot;
[Operators (21 functions)](#operators-21-functions) &middot;
[Polynomials (63 functions)](PARI_PART1-p1.md#polynomials-63-functions) &middot;
[Programming (12 functions)](PARI_PART1-p1.md#programming-12-functions) &middot;
[Quadratic (13 functions)](PARI_PART1-p1.md#quadratic-13-functions) &middot;
[Sums (39 functions)](PARI_PART1-p1.md#sums-39-functions) &middot;
[Transcendental (75 functions)](PARI_PART1-p1.md#transcendental-75-functions) &middot;
[Znstar (27 functions)](PARI_PART1-p1.md#znstar-27-functions)

## Interface

<pre>
signature PARI_PART1 =
sig
  type <a href="#type-args">args</a> = PariGen.gen list
  val <a href="#val-bernfrac">bernfrac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernpol">bernpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernreal">bernreal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernvec">bernvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-binomial">binomial</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-eulerfrac">eulerfrac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-eulerianpol">eulerianpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-eulerpol">eulerpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-eulerreal">eulerreal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-eulervec">eulervec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-fibonacci">fibonacci</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-hammingweight">hammingweight</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-harmonic">harmonic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-numbpart">numbpart</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-numtoperm">numtoperm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-partitions">partitions</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-permcycles">permcycles</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-permorder">permorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-permsign">permsign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-permtonum">permtonum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-stirling">stirling</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-col">Col</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-colrev">Colrev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-list">List</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-map">Map</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mat">Mat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mod">Mod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-pol">Pol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-polrev">Polrev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfb">Qfb</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ser">Ser</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-set">Set</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-str">Str</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vec">Vec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecrev">Vecrev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecsmall">Vecsmall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-binary">binary</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitand">bitand</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitclear">bitclear</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitflip">bitflip</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitneg">bitneg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitnegimply">bitnegimply</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitor">bitor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitprecision">bitprecision</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitset">bitset</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bittest">bittest</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bitxor">bitxor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ceil">ceil</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-centerlift">centerlift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-characteristic">characteristic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-component">component</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-conj">conj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-denominator">denominator</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-digits">digits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-exponent">exponent</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-floor">floor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-frac">frac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-fromdigits">fromdigits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-imag">imag</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-length">length</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lift">lift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-liftall">liftall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-liftint">liftint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-liftpol">liftpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-norm">norm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-numerator">numerator</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-oo">oo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-padicprec">padicprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-precision">precision</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-random">random</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-real">real</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-round">round</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-serchop">serchop</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-serprec">serprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-simplify">simplify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sizebyte">sizebyte</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sizedigit">sizedigit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-truncate">truncate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-valuation">valuation</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-varhigher">varhigher</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-variable">variable</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-variables">variables</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-varlower">varlower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfun">lfun</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfuncheckfeq">lfuncheckfeq</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfuncost">lfuncost</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfuncreate">lfuncreate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfundiv">lfundiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfundual">lfundual</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunhardy">lfunhardy</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfuninit">lfuninit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunlambda">lfunlambda</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunmul">lfunmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunorderzero">lfunorderzero</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunrootres">lfunrootres</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunshift">lfunshift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfuntheta">lfuntheta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunthetacost">lfunthetacost</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunthetainit">lfunthetainit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lfunzeros">lfunzeros</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algdep">algdep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-charpoly">charpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-concat">concat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-dirpowers">dirpowers</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-forqfvec">forqfvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-lindep">lindep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matadjoint">matadjoint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matcompanion">matcompanion</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matconcat">matconcat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matdet">matdet</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matdetint">matdetint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matdetmod">matdetmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matdiagonal">matdiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mateigen">mateigen</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matfrobenius">matfrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mathess">mathess</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mathilbert">mathilbert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mathnf">mathnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mathnfmod">mathnfmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mathnfmodid">mathnfmodid</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mathouseholder">mathouseholder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matid">matid</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matimage">matimage</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matimagecompl">matimagecompl</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matimagemod">matimagemod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matindexrank">matindexrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matintersect">matintersect</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matinverseimage">matinverseimage</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matinvmod">matinvmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matisdiagonal">matisdiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matker">matker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matkerint">matkerint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matkermod">matkermod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matmodhnf">matmodhnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matmuldiagonal">matmuldiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matmultodiagonal">matmultodiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matpascal">matpascal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matpermanent">matpermanent</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matqr">matqr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matrank">matrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matreduce">matreduce</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matrix">matrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matrixqz">matrixqz</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matsize">matsize</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matsnf">matsnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matsolve">matsolve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matsolvemod">matsolvemod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-matsupplement">matsupplement</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-mattranspose">mattranspose</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-minpoly">minpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-norml2">norml2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-normlp">normlp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-powers">powers</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfauto">qfauto</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfautoexport">qfautoexport</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfbil">qfbil</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfcholesky">qfcholesky</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfcvp">qfcvp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfeval">qfeval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfgaussred">qfgaussred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfisom">qfisom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfisominit">qfisominit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfjacobi">qfjacobi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qflll">qflll</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qflllgram">qflllgram</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfminim">qfminim</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfminimize">qfminimize</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfnorm">qfnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qforbits">qforbits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfparam">qfparam</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfperfection">qfperfection</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfrep">qfrep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfsign">qfsign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-qfsolve">qfsolve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setbinop">setbinop</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setdelta">setdelta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setintersect">setintersect</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setisset">setisset</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setminus">setminus</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setsearch">setsearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-setunion">setunion</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-snfrank">snfrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-trace">trace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecextract">vecextract</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecprod">vecprod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecsearch">vecsearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecsort">vecsort</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vecsum">vecsum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vector">vector</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vectorsmall">vectorsmall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-vectorv">vectorv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-m_cyc">m_cyc</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-m_gen">m_gen</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-m_group">m_group</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-m_mod">m_mod</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-m_no">m_no</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-m_orders">m_orders</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-m_p">m_p</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="#val-newtonpoly">newtonpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-subgrouplist">subgrouplist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-addprimes">addprimes</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bigomega">bigomega</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-core">core</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-coredisc">coredisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-dirdiv">dirdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-direuler">direuler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-dirmul">dirmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-dirpowerssum">dirpowerssum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-divisors">divisors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-divisorslenstra">divisorslenstra</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-eulerphi">eulerphi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factor">factor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factorback">factorback</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factorcantor">factorcantor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factorff">factorff</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factorial">factorial</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factorint">factorint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factormod">factormod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factormodddf">factormodDDF</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factormodsqf">factormodSQF</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-factormodcyclo">factormodcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffcompomap">ffcompomap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffembed">ffembed</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffextend">ffextend</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-fffrobenius">fffrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffgen">ffgen</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffinit">ffinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffinvmap">ffinvmap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-fflog">fflog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffmap">ffmap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffmaprel">ffmaprel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffnbirred">ffnbirred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-fforder">fforder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ffprimroot">ffprimroot</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-hilbert">hilbert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-isfundamental">isfundamental</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ispolygonal">ispolygonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ispower">ispower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ispowerful">ispowerful</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-isprime">isprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-isprimepower">isprimepower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ispseudoprime">ispseudoprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ispseudoprimepower">ispseudoprimepower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-issquare">issquare</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-issquarefree">issquarefree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-istotient">istotient</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-logint">logint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-moebius">moebius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-nextprime">nextprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-numdiv">numdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-omega">omega</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-precprime">precprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-prime">prime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-primecert">primecert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-primecertexport">primecertexport</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-primecertisvalid">primecertisvalid</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-primeisregular">primeisregular</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-primepi">primepi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-primes">primes</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-ramanujantau">ramanujantau</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-randomprime">randomprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-removeprimes">removeprimes</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sigma">sigma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sqrtint">sqrtint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sqrtnint">sqrtnint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sumdedekind">sumdedekind</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-sumdigits">sumdigits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bestappr">bestappr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bestapprpade">bestapprPade</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bezout">bezout</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-chinese">chinese</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-cmp">cmp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-content">content</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-contfrac">contfrac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-contfracpnqn">contfracpnqn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-divrem">divrem</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-gcd">gcd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-gcdext">gcdext</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-halfgcd">halfgcd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-lcm">lcm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-lex">lex</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-max">max</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-min">min</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-shift">shift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-shiftmul">shiftmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sign">sign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-vecmax">vecmax</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-vecmin">vecmin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-o">O</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-bezoutres">bezoutres</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-deriv">deriv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-derivn">derivn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-diffop">diffop</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-eval">eval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-factorpadic">factorpadic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-fft">fft</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-fftinv">fftinv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intformal">intformal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-padicappr">padicappr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-padicfields">padicfields</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polchebyshev">polchebyshev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polclass">polclass</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polcoef">polcoef</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polcoeff">polcoeff</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polcyclo">polcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polcyclofactors">polcyclofactors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poldegree">poldegree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poldisc">poldisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poldiscfactors">poldiscfactors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poldiscreduced">poldiscreduced</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polfromroots">polfromroots</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polgraeffe">polgraeffe</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polhensellift">polhensellift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polhermite">polhermite</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polinterpolate">polinterpolate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polisclass">polisclass</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poliscyclo">poliscyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poliscycloprod">poliscycloprod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polisirreducible">polisirreducible</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-pollaguerre">pollaguerre</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-pollead">pollead</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-pollegendre">pollegendre</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polmodular">polmodular</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polrecip">polrecip</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polresultant">polresultant</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polresultantext">polresultantext</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polroots">polroots</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polrootsbound">polrootsbound</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polrootsff">polrootsff</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polrootsmod">polrootsmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polrootspadic">polrootspadic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polrootsreal">polrootsreal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polsturm">polsturm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polsubcyclo">polsubcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polsubcyclofast">polsubcyclofast</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polsylvestermatrix">polsylvestermatrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polsym">polsym</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poltchebi">poltchebi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polteichmuller">polteichmuller</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-poltomonic">poltomonic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polzagier">polzagier</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-seralgdep">seralgdep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-serconvol">serconvol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-serdiffdep">serdiffdep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-serlaplace">serlaplace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-serreverse">serreverse</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-subst">subst</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-substpol">substpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-substvec">substvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumformal">sumformal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-taylor">taylor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-forcomposite">forcomposite</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-fordiv">fordiv</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-fordivfactored">fordivfactored</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forfactored">forfactored</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forpart">forpart</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forperm">forperm</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forprime">forprime</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forprimestep">forprimestep</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forsquarefree">forsquarefree</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forsubgroup">forsubgroup</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forsubset">forsubset</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-forvec">forvec</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI_PART1-p1.md#val-qfbclassno">qfbclassno</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbcomp">qfbcomp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbcompraw">qfbcompraw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbcornacchia">qfbcornacchia</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbhclassno">qfbhclassno</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbnucomp">qfbnucomp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbnupow">qfbnupow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbpow">qfbpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbpowraw">qfbpowraw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbprimeform">qfbprimeform</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbred">qfbred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbredsl2">qfbredsl2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-qfbsolve">qfbsolve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-asympnum">asympnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-asympnumraw">asympnumraw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-contfraceval">contfraceval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-contfracinit">contfracinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-derivnum">derivnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intcirc">intcirc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intfuncinit">intfuncinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intnum">intnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intnumgauss">intnumgauss</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intnumgaussinit">intnumgaussinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intnuminit">intnuminit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intnumosc">intnumosc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-intnumromb">intnumromb</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-laurentseries">laurentseries</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-limitnum">limitnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-prod">prod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-prodeuler">prodeuler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-prodeulerrat">prodeulerrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-prodinf">prodinf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-prodnumrat">prodnumrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-solve">solve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-solvestep">solvestep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sum">sum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumalt">sumalt</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumdiv">sumdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumdivmult">sumdivmult</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumeulerrat">sumeulerrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-suminf">suminf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnum">sumnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnumap">sumnumap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnumapinit">sumnumapinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnuminit">sumnuminit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnumlagrange">sumnumlagrange</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnumlagrangeinit">sumnumlagrangeinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnummonien">sumnummonien</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnummonieninit">sumnummonieninit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnumrat">sumnumrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumnumsidi">sumnumsidi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sumpos">sumpos</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-catalan">Catalan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-euler">Euler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-i">I</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-pi">Pi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-abs">abs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-acos">acos</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-acosh">acosh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-agm">agm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-airy">airy</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-arg">arg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-asin">asin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-asinh">asinh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-atan">atan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-atanh">atanh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besselh1">besselh1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besselh2">besselh2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besseli">besseli</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besselj">besselj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besseljh">besseljh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besseljzero">besseljzero</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besselk">besselk</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besseln">besseln</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-bessely">bessely</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-besselyzero">besselyzero</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-cos">cos</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-cosh">cosh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-cotan">cotan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-cotanh">cotanh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-dilog">dilog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-eint1">eint1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-elle">ellE</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-ellk">ellK</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-elljacobi">elljacobi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-erfc">erfc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-eta">eta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-exp">exp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-expm1">expm1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-gamma">gamma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-gammah">gammah</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-gammamellininv">gammamellininv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-gammamellininvasymp">gammamellininvasymp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-gammamellininvinit">gammamellininvinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-hypergeom">hypergeom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-hyperu">hyperu</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-incgam">incgam</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-incgamc">incgamc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-lambertw">lambertw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-lerchphi">lerchphi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-lerchzeta">lerchzeta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-lngamma">lngamma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-log">log</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-log1p">log1p</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polylog">polylog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-polylogmult">polylogmult</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-psi">psi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-rootsof1">rootsof1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sin">sin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sinc">sinc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sinh">sinh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sqr">sqr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sqrt">sqrt</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-sqrtn">sqrtn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-tan">tan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-tanh">tanh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-teichmuller">teichmuller</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-theta">theta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-thetanull">thetanull</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-thetanullk">thetanullk</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-weber">weber</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zeta">zeta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zetahurwitz">zetahurwitz</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zetamult">zetamult</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zetamultall">zetamultall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zetamultconvert">zetamultconvert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zetamultdual">zetamultdual</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-charconj">charconj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-chardiv">chardiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-chareval">chareval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-chargalois">chargalois</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-charker">charker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-charmul">charmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-charorder">charorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-charpow">charpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-kronecker">kronecker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znchar">znchar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zncharconductor">zncharconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znchardecompose">znchardecompose</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znchargauss">znchargauss</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zncharinduce">zncharinduce</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zncharisodd">zncharisodd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znchartokronecker">znchartokronecker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znchartoprimitive">znchartoprimitive</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znconreychar">znconreychar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znconreyconductor">znconreyconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znconreyexp">znconreyexp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znconreylog">znconreylog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-zncoppersmith">zncoppersmith</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znlog">znlog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znorder">znorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znprimroot">znprimroot</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znstar">znstar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI_PART1-p1.md#val-znsubgroupgenerators">znsubgroupgenerators</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
end
</pre>

### <a name="type-args"></a>`args`

```sml
type args = PariGen.gen list
```

Argument list passed to a GP function (`[a1, a2, ...]`, matching GP's optional trailing arguments and flags).

## Combinatorics (21 functions)

### <a name="val-bernfrac"></a>`bernfrac`

```sml
val bernfrac : PariGen.ctx -> args -> PariGen.gen
```

`bernfrac ctx args` invokes PARI/GP [`bernfrac`](#val-bernfrac) via `lib/math/nt` `Comb (bernfrac)`.

**Equivalents** PARI/GP [`bernfrac`](#val-bernfrac).

### <a name="val-bernpol"></a>`bernpol`

```sml
val bernpol : PariGen.ctx -> args -> PariGen.gen
```

`bernpol ctx args` invokes PARI/GP [`bernpol`](#val-bernpol) via `lib/math/poly` `SpecialPoly (bernpol)`.

**Equivalents** PARI/GP [`bernpol`](#val-bernpol).

### <a name="val-bernreal"></a>`bernreal`

```sml
val bernreal : PariGen.ctx -> args -> PariGen.gen
```

`bernreal ctx args` invokes PARI/GP [`bernreal`](#val-bernreal) via `lib/math/nt` `Comb (bernreal)`.

**Equivalents** PARI/GP [`bernreal`](#val-bernreal).

### <a name="val-bernvec"></a>`bernvec`

```sml
val bernvec : PariGen.ctx -> args -> PariGen.gen
```

`bernvec ctx args` invokes PARI/GP [`bernvec`](#val-bernvec) via `lib/math/nt` `Comb (bernvec)`.

**Equivalents** PARI/GP [`bernvec`](#val-bernvec).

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

## Conversions (62 functions)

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

## L functions (17 functions)

### <a name="val-lfun"></a>`lfun`

```sml
val lfun : PariGen.ctx -> args -> PariGen.gen
```

`lfun ctx args` invokes PARI/GP [`lfun`](#val-lfun) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfun)`.

**Equivalents** PARI/GP [`lfun`](#val-lfun).

### <a name="val-lfuncheckfeq"></a>`lfuncheckfeq`

```sml
val lfuncheckfeq : PariGen.ctx -> args -> PariGen.gen
```

`lfuncheckfeq ctx args` invokes PARI/GP [`lfuncheckfeq`](#val-lfuncheckfeq) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncheckfeq)`.

**Equivalents** PARI/GP [`lfuncheckfeq`](#val-lfuncheckfeq).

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

## Member functions (7 functions)

### <a name="val-m_cyc"></a>`m_cyc`

```sml
val m_cyc : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_cyc ctx x` extracts PARI/GP member `_.cyc` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.cyc)`.

**Equivalents** PARI/GP `_.cyc`.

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

### <a name="val-m_mod"></a>`m_mod`

```sml
val m_mod : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_mod ctx x` extracts PARI/GP member `_.mod` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.mod)`.

**Equivalents** PARI/GP `_.mod`.

### <a name="val-m_no"></a>`m_no`

```sml
val m_no : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_no ctx x` extracts PARI/GP member `_.no` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.no)`.

**Equivalents** PARI/GP `_.no`.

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

## Number fields (2 functions)

### <a name="val-newtonpoly"></a>`newtonpoly`

```sml
val newtonpoly : PariGen.ctx -> args -> PariGen.gen
```

`newtonpoly ctx args` invokes PARI/GP [`newtonpoly`](#val-newtonpoly) via `lib/math/padic` [`PadicPoly.newtonPoly`](../../../math/padic/sig/PADIC_POLY.md#val-newtonpoly).

**Equivalents** PARI/GP [`newtonpoly`](#val-newtonpoly).

### <a name="val-subgrouplist"></a>`subgrouplist`

```sml
val subgrouplist : PariGen.ctx -> args -> PariGen.gen
```

`subgrouplist ctx args` invokes PARI/GP [`subgrouplist`](#val-subgrouplist) via `lib/math/algebra` [`AbelianGroup.subgroupList`](../../../math/algebra/sig/ABELIAN_GROUP.md#val-subgrouplist).

**Equivalents** PARI/GP [`subgrouplist`](#val-subgrouplist).

## Number theoretical (67 functions)

### <a name="val-addprimes"></a>`addprimes`

```sml
val addprimes : PariGen.ctx -> args -> PariGen.gen
```

`addprimes ctx args` invokes PARI/GP [`addprimes`](#val-addprimes) via `lib/math/nt` `FactorInt (addprimes)`.

**Equivalents** PARI/GP [`addprimes`](#val-addprimes).

### <a name="val-bigomega"></a>`bigomega`

```sml
val bigomega : PariGen.ctx -> args -> PariGen.gen
```

`bigomega ctx args` invokes PARI/GP [`bigomega`](#val-bigomega) via `lib/math/nt` `ArithFn (bigomega)`.

**Equivalents** PARI/GP [`bigomega`](#val-bigomega).

### <a name="val-core"></a>`core`

```sml
val core : PariGen.ctx -> args -> PariGen.gen
```

`core ctx args` invokes PARI/GP [`core`](#val-core) via `lib/math/nt` `ArithFn (core)`.

**Equivalents** PARI/GP [`core`](#val-core).

### <a name="val-coredisc"></a>`coredisc`

```sml
val coredisc : PariGen.ctx -> args -> PariGen.gen
```

`coredisc ctx args` invokes PARI/GP [`coredisc`](#val-coredisc) via `lib/math/nt` `ArithFn (coredisc)`.

**Equivalents** PARI/GP [`coredisc`](#val-coredisc).

### <a name="val-dirdiv"></a>`dirdiv`

```sml
val dirdiv : PariGen.ctx -> args -> PariGen.gen
```

`dirdiv ctx args` invokes PARI/GP [`dirdiv`](#val-dirdiv) via `lib/math/nt` `ArithFn (dirdiv)`.

**Equivalents** PARI/GP [`dirdiv`](#val-dirdiv).

### <a name="val-direuler"></a>`direuler`

```sml
val direuler : PariGen.ctx -> args -> PariGen.gen
```

`direuler ctx args` invokes PARI/GP [`direuler`](#val-direuler) via `lib/math/nt` `ArithFn (direuler)`.

**Equivalents** PARI/GP [`direuler`](#val-direuler).

### <a name="val-dirmul"></a>`dirmul`

```sml
val dirmul : PariGen.ctx -> args -> PariGen.gen
```

`dirmul ctx args` invokes PARI/GP [`dirmul`](#val-dirmul) via `lib/math/nt` `ArithFn (dirmul)`.

**Equivalents** PARI/GP [`dirmul`](#val-dirmul).

### <a name="val-dirpowerssum"></a>`dirpowerssum`

```sml
val dirpowerssum : PariGen.ctx -> args -> PariGen.gen
```

`dirpowerssum ctx args` invokes PARI/GP [`dirpowerssum`](#val-dirpowerssum) via `lib/math/nt` `ArithFn (dirpowerssum)`.

**Equivalents** PARI/GP [`dirpowerssum`](#val-dirpowerssum).

### <a name="val-divisors"></a>`divisors`

```sml
val divisors : PariGen.ctx -> args -> PariGen.gen
```

`divisors ctx args` invokes PARI/GP [`divisors`](#val-divisors) via `lib/math/nt` `FactorInt (divisors)`.

**Equivalents** PARI/GP [`divisors`](#val-divisors).

### <a name="val-divisorslenstra"></a>`divisorslenstra`

```sml
val divisorslenstra : PariGen.ctx -> args -> PariGen.gen
```

`divisorslenstra ctx args` invokes PARI/GP [`divisorslenstra`](#val-divisorslenstra) via `lib/math/nt` `FactorInt (divisorslenstra)`.

**Equivalents** PARI/GP [`divisorslenstra`](#val-divisorslenstra).

### <a name="val-eulerphi"></a>`eulerphi`

```sml
val eulerphi : PariGen.ctx -> args -> PariGen.gen
```

`eulerphi ctx args` invokes PARI/GP [`eulerphi`](#val-eulerphi) via `lib/math/nt` `ArithFn (eulerphi)`.

**Equivalents** PARI/GP [`eulerphi`](#val-eulerphi).

### <a name="val-factor"></a>`factor`

```sml
val factor : PariGen.ctx -> args -> PariGen.gen
```

`factor ctx args` invokes PARI/GP [`factor`](#val-factor) via `lib/math/poly` `PolyCtx / PolyFactor (factor)`.

**Equivalents** PARI/GP [`factor`](#val-factor).

### <a name="val-factorback"></a>`factorback`

```sml
val factorback : PariGen.ctx -> args -> PariGen.gen
```

`factorback ctx args` invokes PARI/GP [`factorback`](#val-factorback) via `lib/math/nt` `FactorInt (factorback)`.

**Equivalents** PARI/GP [`factorback`](#val-factorback).

### <a name="val-factorcantor"></a>`factorcantor`

```sml
val factorcantor : PariGen.ctx -> args -> PariGen.gen
```

`factorcantor ctx args` invokes PARI/GP [`factorcantor`](#val-factorcantor) via `lib/math/poly` `PolyCtx / PolyFactor (factorcantor)`.

**Equivalents** PARI/GP [`factorcantor`](#val-factorcantor).

### <a name="val-factorff"></a>`factorff`

```sml
val factorff : PariGen.ctx -> args -> PariGen.gen
```

`factorff ctx args` invokes PARI/GP [`factorff`](#val-factorff) via `lib/math/poly` `PolyCtx / PolyFactor (factorff)`.

**Equivalents** PARI/GP [`factorff`](#val-factorff).

### <a name="val-factorial"></a>`factorial`

```sml
val factorial : PariGen.ctx -> args -> PariGen.gen
```

`factorial ctx args` invokes PARI/GP [`factorial`](#val-factorial) via `lib/math/nt` [`Comb.factorial`](../../../math/nt/sig/COMB.md#val-factorial).

**Equivalents** PARI/GP [`factorial`](#val-factorial).

### <a name="val-factorint"></a>`factorint`

```sml
val factorint : PariGen.ctx -> args -> PariGen.gen
```

`factorint ctx args` invokes PARI/GP [`factorint`](#val-factorint) via `lib/math/nt` `FactorInt (factorint)`.

**Equivalents** PARI/GP [`factorint`](#val-factorint).

### <a name="val-factormod"></a>`factormod`

```sml
val factormod : PariGen.ctx -> args -> PariGen.gen
```

`factormod ctx args` invokes PARI/GP [`factormod`](#val-factormod) via `lib/math/poly` `PolyCtx / PolyFactor (factormod)`.

**Equivalents** PARI/GP [`factormod`](#val-factormod).

### <a name="val-factormodddf"></a>`factormodDDF`

```sml
val factormodDDF : PariGen.ctx -> args -> PariGen.gen
```

`factormodDDF ctx args` invokes PARI/GP [`factormodDDF`](#val-factormodddf) via `lib/math/poly` `PolyCtx / PolyFactor (factormodDDF)`.

**Equivalents** PARI/GP [`factormodDDF`](#val-factormodddf).

### <a name="val-factormodsqf"></a>`factormodSQF`

```sml
val factormodSQF : PariGen.ctx -> args -> PariGen.gen
```

`factormodSQF ctx args` invokes PARI/GP [`factormodSQF`](#val-factormodsqf) via `lib/math/poly` `PolyCtx / PolyFactor (factormodSQF)`.

**Equivalents** PARI/GP [`factormodSQF`](#val-factormodsqf).

### <a name="val-factormodcyclo"></a>`factormodcyclo`

```sml
val factormodcyclo : PariGen.ctx -> args -> PariGen.gen
```

`factormodcyclo ctx args` invokes PARI/GP [`factormodcyclo`](#val-factormodcyclo) via `lib/math/poly` `PolyCtx / PolyFactor (factormodcyclo)`.

**Equivalents** PARI/GP [`factormodcyclo`](#val-factormodcyclo).

### <a name="val-ffcompomap"></a>`ffcompomap`

```sml
val ffcompomap : PariGen.ctx -> args -> PariGen.gen
```

`ffcompomap ctx args` invokes PARI/GP [`ffcompomap`](#val-ffcompomap) via `lib/math/algebra` `FiniteField (ffcompomap)`.

**Equivalents** PARI/GP [`ffcompomap`](#val-ffcompomap).

### <a name="val-ffembed"></a>`ffembed`

```sml
val ffembed : PariGen.ctx -> args -> PariGen.gen
```

`ffembed ctx args` invokes PARI/GP [`ffembed`](#val-ffembed) via `lib/math/algebra` `FiniteField (ffembed)`.

**Equivalents** PARI/GP [`ffembed`](#val-ffembed).

### <a name="val-ffextend"></a>`ffextend`

```sml
val ffextend : PariGen.ctx -> args -> PariGen.gen
```

`ffextend ctx args` invokes PARI/GP [`ffextend`](#val-ffextend) via `lib/math/algebra` `FiniteField (ffextend)`.

**Equivalents** PARI/GP [`ffextend`](#val-ffextend).

### <a name="val-fffrobenius"></a>`fffrobenius`

```sml
val fffrobenius : PariGen.ctx -> args -> PariGen.gen
```

`fffrobenius ctx args` invokes PARI/GP [`fffrobenius`](#val-fffrobenius) via `lib/math/algebra` `FiniteField (fffrobenius)`.

**Equivalents** PARI/GP [`fffrobenius`](#val-fffrobenius).

### <a name="val-ffgen"></a>`ffgen`

```sml
val ffgen : PariGen.ctx -> args -> PariGen.gen
```

`ffgen ctx args` invokes PARI/GP [`ffgen`](#val-ffgen) via `lib/math/algebra` `FiniteField (ffgen)`.

**Equivalents** PARI/GP [`ffgen`](#val-ffgen).

### <a name="val-ffinit"></a>`ffinit`

```sml
val ffinit : PariGen.ctx -> args -> PariGen.gen
```

`ffinit ctx args` invokes PARI/GP [`ffinit`](#val-ffinit) via `lib/math/algebra` `FiniteField (ffinit)`.

**Equivalents** PARI/GP [`ffinit`](#val-ffinit).

### <a name="val-ffinvmap"></a>`ffinvmap`

```sml
val ffinvmap : PariGen.ctx -> args -> PariGen.gen
```

`ffinvmap ctx args` invokes PARI/GP [`ffinvmap`](#val-ffinvmap) via `lib/math/algebra` `FiniteField (ffinvmap)`.

**Equivalents** PARI/GP [`ffinvmap`](#val-ffinvmap).

### <a name="val-fflog"></a>`fflog`

```sml
val fflog : PariGen.ctx -> args -> PariGen.gen
```

`fflog ctx args` invokes PARI/GP [`fflog`](#val-fflog) via `lib/math/algebra` `FiniteField (fflog)`.

**Equivalents** PARI/GP [`fflog`](#val-fflog).

### <a name="val-ffmap"></a>`ffmap`

```sml
val ffmap : PariGen.ctx -> args -> PariGen.gen
```

`ffmap ctx args` invokes PARI/GP [`ffmap`](#val-ffmap) via `lib/math/algebra` `FiniteField (ffmap)`.

**Equivalents** PARI/GP [`ffmap`](#val-ffmap).

### <a name="val-ffmaprel"></a>`ffmaprel`

```sml
val ffmaprel : PariGen.ctx -> args -> PariGen.gen
```

`ffmaprel ctx args` invokes PARI/GP [`ffmaprel`](#val-ffmaprel) via `lib/math/algebra` `FiniteField (ffmaprel)`.

**Equivalents** PARI/GP [`ffmaprel`](#val-ffmaprel).

### <a name="val-ffnbirred"></a>`ffnbirred`

```sml
val ffnbirred : PariGen.ctx -> args -> PariGen.gen
```

`ffnbirred ctx args` invokes PARI/GP [`ffnbirred`](#val-ffnbirred) via `lib/math/algebra` `FiniteField (ffnbirred)`.

**Equivalents** PARI/GP [`ffnbirred`](#val-ffnbirred).

### <a name="val-fforder"></a>`fforder`

```sml
val fforder : PariGen.ctx -> args -> PariGen.gen
```

`fforder ctx args` invokes PARI/GP [`fforder`](#val-fforder) via `lib/math/algebra` `FiniteField (fforder)`.

**Equivalents** PARI/GP [`fforder`](#val-fforder).

### <a name="val-ffprimroot"></a>`ffprimroot`

```sml
val ffprimroot : PariGen.ctx -> args -> PariGen.gen
```

`ffprimroot ctx args` invokes PARI/GP [`ffprimroot`](#val-ffprimroot) via `lib/math/algebra` `FiniteField (ffprimroot)`.

**Equivalents** PARI/GP [`ffprimroot`](#val-ffprimroot).

### <a name="val-hilbert"></a>`hilbert`

```sml
val hilbert : PariGen.ctx -> args -> PariGen.gen
```

`hilbert ctx args` invokes PARI/GP [`hilbert`](#val-hilbert) via `lib/math/nt` `ArithFn (hilbert)`.

**Equivalents** PARI/GP [`hilbert`](#val-hilbert).

### <a name="val-isfundamental"></a>`isfundamental`

```sml
val isfundamental : PariGen.ctx -> args -> PariGen.gen
```

`isfundamental ctx args` invokes PARI/GP [`isfundamental`](#val-isfundamental) via `lib/math/nt` `ArithFn (isfundamental)`.

**Equivalents** PARI/GP [`isfundamental`](#val-isfundamental).

### <a name="val-ispolygonal"></a>`ispolygonal`

```sml
val ispolygonal : PariGen.ctx -> args -> PariGen.gen
```

`ispolygonal ctx args` invokes PARI/GP [`ispolygonal`](#val-ispolygonal) via `lib/math/algebra` `MathBits (ispolygonal)`.

**Equivalents** PARI/GP [`ispolygonal`](#val-ispolygonal).

### <a name="val-ispower"></a>`ispower`

```sml
val ispower : PariGen.ctx -> args -> PariGen.gen
```

`ispower ctx args` invokes PARI/GP [`ispower`](#val-ispower) via `lib/math/algebra` `MathBits (ispower)`.

**Equivalents** PARI/GP [`ispower`](#val-ispower).

### <a name="val-ispowerful"></a>`ispowerful`

```sml
val ispowerful : PariGen.ctx -> args -> PariGen.gen
```

`ispowerful ctx args` invokes PARI/GP [`ispowerful`](#val-ispowerful) via `lib/math/nt` `ArithFn (ispowerful)`.

**Equivalents** PARI/GP [`ispowerful`](#val-ispowerful).

### <a name="val-isprime"></a>`isprime`

```sml
val isprime : PariGen.ctx -> args -> PariGen.gen
```

`isprime ctx args` invokes PARI/GP [`isprime`](#val-isprime) via `lib/math/nt` `Prime (isprime)`.

**Equivalents** PARI/GP [`isprime`](#val-isprime).

### <a name="val-isprimepower"></a>`isprimepower`

```sml
val isprimepower : PariGen.ctx -> args -> PariGen.gen
```

`isprimepower ctx args` invokes PARI/GP [`isprimepower`](#val-isprimepower) via `lib/math/nt` `Prime (isprimepower)`.

**Equivalents** PARI/GP [`isprimepower`](#val-isprimepower).

### <a name="val-ispseudoprime"></a>`ispseudoprime`

```sml
val ispseudoprime : PariGen.ctx -> args -> PariGen.gen
```

`ispseudoprime ctx args` invokes PARI/GP [`ispseudoprime`](#val-ispseudoprime) via `lib/math/nt` `Prime (ispseudoprime)`.

**Equivalents** PARI/GP [`ispseudoprime`](#val-ispseudoprime).

### <a name="val-ispseudoprimepower"></a>`ispseudoprimepower`

```sml
val ispseudoprimepower : PariGen.ctx -> args -> PariGen.gen
```

`ispseudoprimepower ctx args` invokes PARI/GP [`ispseudoprimepower`](#val-ispseudoprimepower) via `lib/math/nt` `Prime (ispseudoprimepower)`.

**Equivalents** PARI/GP [`ispseudoprimepower`](#val-ispseudoprimepower).

### <a name="val-issquare"></a>`issquare`

```sml
val issquare : PariGen.ctx -> args -> PariGen.gen
```

`issquare ctx args` invokes PARI/GP [`issquare`](#val-issquare) via `lib/math/algebra` `MathBits (issquare)`.

**Equivalents** PARI/GP [`issquare`](#val-issquare).

### <a name="val-issquarefree"></a>`issquarefree`

```sml
val issquarefree : PariGen.ctx -> args -> PariGen.gen
```

`issquarefree ctx args` invokes PARI/GP [`issquarefree`](#val-issquarefree) via `lib/math/nt` `ArithFn (issquarefree)`.

**Equivalents** PARI/GP [`issquarefree`](#val-issquarefree).

### <a name="val-istotient"></a>`istotient`

```sml
val istotient : PariGen.ctx -> args -> PariGen.gen
```

`istotient ctx args` invokes PARI/GP [`istotient`](#val-istotient) via `lib/math/nt` `ArithFn (istotient)`.

**Equivalents** PARI/GP [`istotient`](#val-istotient).

### <a name="val-logint"></a>`logint`

```sml
val logint : PariGen.ctx -> args -> PariGen.gen
```

`logint ctx args` invokes PARI/GP [`logint`](#val-logint) via `lib/math/algebra` `MathBits (logint)`.

**Equivalents** PARI/GP [`logint`](#val-logint).

### <a name="val-moebius"></a>`moebius`

```sml
val moebius : PariGen.ctx -> args -> PariGen.gen
```

`moebius ctx args` invokes PARI/GP [`moebius`](#val-moebius) via `lib/math/nt` `ArithFn (moebius)`.

**Equivalents** PARI/GP [`moebius`](#val-moebius).

### <a name="val-nextprime"></a>`nextprime`

```sml
val nextprime : PariGen.ctx -> args -> PariGen.gen
```

`nextprime ctx args` invokes PARI/GP [`nextprime`](#val-nextprime) via `lib/math/nt` `Prime (nextprime)`.

**Equivalents** PARI/GP [`nextprime`](#val-nextprime).

### <a name="val-numdiv"></a>`numdiv`

```sml
val numdiv : PariGen.ctx -> args -> PariGen.gen
```

`numdiv ctx args` invokes PARI/GP [`numdiv`](#val-numdiv) via `lib/math/nt` `ArithFn (numdiv)`.

**Equivalents** PARI/GP [`numdiv`](#val-numdiv).

### <a name="val-omega"></a>`omega`

```sml
val omega : PariGen.ctx -> args -> PariGen.gen
```

`omega ctx args` invokes PARI/GP [`omega`](#val-omega) via `lib/math/nt` `ArithFn (omega)`.

**Equivalents** PARI/GP [`omega`](#val-omega).

### <a name="val-precprime"></a>`precprime`

```sml
val precprime : PariGen.ctx -> args -> PariGen.gen
```

`precprime ctx args` invokes PARI/GP [`precprime`](#val-precprime) via `lib/math/nt` `Prime (precprime)`.

**Equivalents** PARI/GP [`precprime`](#val-precprime).

### <a name="val-prime"></a>`prime`

```sml
val prime : PariGen.ctx -> args -> PariGen.gen
```

`prime ctx args` invokes PARI/GP [`prime`](#val-prime) via `lib/math/nt` `Prime (prime)`.

**Equivalents** PARI/GP [`prime`](#val-prime).

### <a name="val-primecert"></a>`primecert`

```sml
val primecert : PariGen.ctx -> args -> PariGen.gen
```

`primecert ctx args` invokes PARI/GP [`primecert`](#val-primecert) via `lib/math/nt` `Prime (primecert)`.

**Equivalents** PARI/GP [`primecert`](#val-primecert).

### <a name="val-primecertexport"></a>`primecertexport`

```sml
val primecertexport : PariGen.ctx -> args -> PariGen.gen
```

`primecertexport ctx args` invokes PARI/GP [`primecertexport`](#val-primecertexport) via `lib/math/nt` `Prime (primecertexport)`.

**Equivalents** PARI/GP [`primecertexport`](#val-primecertexport).

### <a name="val-primecertisvalid"></a>`primecertisvalid`

```sml
val primecertisvalid : PariGen.ctx -> args -> PariGen.gen
```

`primecertisvalid ctx args` invokes PARI/GP [`primecertisvalid`](#val-primecertisvalid) via `lib/math/nt` `Prime (primecertisvalid)`.

**Equivalents** PARI/GP [`primecertisvalid`](#val-primecertisvalid).

### <a name="val-primeisregular"></a>`primeisregular`

```sml
val primeisregular : PariGen.ctx -> args -> PariGen.gen
```

`primeisregular ctx args` invokes PARI/GP [`primeisregular`](#val-primeisregular) via `lib/math/nt` `Prime (primeisregular)`.

**Equivalents** PARI/GP [`primeisregular`](#val-primeisregular).

### <a name="val-primepi"></a>`primepi`

```sml
val primepi : PariGen.ctx -> args -> PariGen.gen
```

`primepi ctx args` invokes PARI/GP [`primepi`](#val-primepi) via `lib/math/nt` `Prime (primepi)`.

**Equivalents** PARI/GP [`primepi`](#val-primepi).

### <a name="val-primes"></a>`primes`

```sml
val primes : PariGen.ctx -> args -> PariGen.gen
```

`primes ctx args` invokes PARI/GP [`primes`](#val-primes) via `lib/math/nt` `Prime (primes)`.

**Equivalents** PARI/GP [`primes`](#val-primes).

### <a name="val-ramanujantau"></a>`ramanujantau`

```sml
val ramanujantau : PariGen.ctx -> args -> PariGen.gen
```

`ramanujantau ctx args` invokes PARI/GP [`ramanujantau`](#val-ramanujantau) via `lib/math/nt` `ArithFn (ramanujantau)`.

**Equivalents** PARI/GP [`ramanujantau`](#val-ramanujantau).

### <a name="val-randomprime"></a>`randomprime`

```sml
val randomprime : PariGen.ctx -> args -> PariGen.gen
```

`randomprime ctx args` invokes PARI/GP [`randomprime`](#val-randomprime) via `lib/math/nt` `Prime (randomprime)`.

**Equivalents** PARI/GP [`randomprime`](#val-randomprime).

### <a name="val-removeprimes"></a>`removeprimes`

```sml
val removeprimes : PariGen.ctx -> args -> PariGen.gen
```

`removeprimes ctx args` invokes PARI/GP [`removeprimes`](#val-removeprimes) via `lib/math/nt` `FactorInt (removeprimes)`.

**Equivalents** PARI/GP [`removeprimes`](#val-removeprimes).

### <a name="val-sigma"></a>`sigma`

```sml
val sigma : PariGen.ctx -> args -> PariGen.gen
```

`sigma ctx args` invokes PARI/GP [`sigma`](#val-sigma) via `lib/math/nt` `ArithFn (sigma)`.

**Equivalents** PARI/GP [`sigma`](#val-sigma).

### <a name="val-sqrtint"></a>`sqrtint`

```sml
val sqrtint : PariGen.ctx -> args -> PariGen.gen
```

`sqrtint ctx args` invokes PARI/GP [`sqrtint`](#val-sqrtint) via `lib/math/algebra` `MathBits (sqrtint)`.

**Equivalents** PARI/GP [`sqrtint`](#val-sqrtint).

### <a name="val-sqrtnint"></a>`sqrtnint`

```sml
val sqrtnint : PariGen.ctx -> args -> PariGen.gen
```

`sqrtnint ctx args` invokes PARI/GP [`sqrtnint`](#val-sqrtnint) via `lib/math/algebra` `MathBits (sqrtnint)`.

**Equivalents** PARI/GP [`sqrtnint`](#val-sqrtnint).

### <a name="val-sumdedekind"></a>`sumdedekind`

```sml
val sumdedekind : PariGen.ctx -> args -> PariGen.gen
```

`sumdedekind ctx args` invokes PARI/GP [`sumdedekind`](#val-sumdedekind) via `lib/math/nt` `ArithFn (sumdedekind)`.

**Equivalents** PARI/GP [`sumdedekind`](#val-sumdedekind).

### <a name="val-sumdigits"></a>`sumdigits`

```sml
val sumdigits : PariGen.ctx -> args -> PariGen.gen
```

`sumdigits ctx args` invokes PARI/GP [`sumdigits`](#val-sumdigits) via `lib/math/algebra` `MathBits (sumdigits)`.

**Equivalents** PARI/GP [`sumdigits`](#val-sumdigits).

## Operators (21 functions)

### <a name="val-bestappr"></a>`bestappr`

```sml
val bestappr : PariGen.ctx -> args -> PariGen.gen
```

`bestappr ctx args` invokes PARI/GP [`bestappr`](#val-bestappr) via `lib/math/poly` `PolyFactor (bestappr)`.

**Equivalents** PARI/GP [`bestappr`](#val-bestappr).

### <a name="val-bestapprpade"></a>`bestapprPade`

```sml
val bestapprPade : PariGen.ctx -> args -> PariGen.gen
```

`bestapprPade ctx args` invokes PARI/GP [`bestapprPade`](#val-bestapprpade) via `lib/math/poly` `PolyFactor (bestapprPade)`.

**Equivalents** PARI/GP [`bestapprPade`](#val-bestapprpade).

### <a name="val-bezout"></a>`bezout`

```sml
val bezout : PariGen.ctx -> args -> PariGen.gen
```

`bezout ctx args` invokes PARI/GP [`bezout`](#val-bezout) via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (bezout)`.

**Equivalents** PARI/GP [`bezout`](#val-bezout).

### <a name="val-chinese"></a>`chinese`

```sml
val chinese : PariGen.ctx -> args -> PariGen.gen
```

`chinese ctx args` invokes PARI/GP [`chinese`](#val-chinese) via `lib/math/algebra` [`Zn.chinese`](../../../math/algebra/sig/ZN.md#val-chinese).

**Equivalents** PARI/GP [`chinese`](#val-chinese).

### <a name="val-cmp"></a>`cmp`

```sml
val cmp : PariGen.ctx -> args -> PariGen.gen
```

`cmp ctx args` invokes PARI/GP [`cmp`](#val-cmp) via `lib/math/algebra` `MathAlg / RingCtx (cmp)`.

**Equivalents** PARI/GP [`cmp`](#val-cmp).

### <a name="val-content"></a>`content`

```sml
val content : PariGen.ctx -> args -> PariGen.gen
```

`content ctx args` invokes PARI/GP [`content`](#val-content) via `lib/math/poly` [`IntPoly.content`](../../../math/poly/sig/INT_POLY.md#val-content).

**Equivalents** PARI/GP [`content`](#val-content).

### <a name="val-contfrac"></a>`contfrac`

```sml
val contfrac : PariGen.ctx -> args -> PariGen.gen
```

`contfrac ctx args` invokes PARI/GP [`contfrac`](#val-contfrac) via `lib/math/poly` `PolyFactor (contfrac)`.

**Equivalents** PARI/GP [`contfrac`](#val-contfrac).

### <a name="val-contfracpnqn"></a>`contfracpnqn`

```sml
val contfracpnqn : PariGen.ctx -> args -> PariGen.gen
```

`contfracpnqn ctx args` invokes PARI/GP [`contfracpnqn`](#val-contfracpnqn) via `lib/math/poly` `PolyFactor (contfracpnqn)`.

**Equivalents** PARI/GP [`contfracpnqn`](#val-contfracpnqn).

### <a name="val-divrem"></a>`divrem`

```sml
val divrem : PariGen.ctx -> args -> PariGen.gen
```

`divrem ctx args` invokes PARI/GP [`divrem`](#val-divrem) via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (divrem)`.

**Equivalents** PARI/GP [`divrem`](#val-divrem).

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : PariGen.ctx -> args -> PariGen.gen
```

`gcd ctx args` invokes PARI/GP [`gcd`](#val-gcd) via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (gcd)`.

**Equivalents** PARI/GP [`gcd`](#val-gcd).

### <a name="val-gcdext"></a>`gcdext`

```sml
val gcdext : PariGen.ctx -> args -> PariGen.gen
```

`gcdext ctx args` invokes PARI/GP [`gcdext`](#val-gcdext) via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (gcdext)`.

**Equivalents** PARI/GP [`gcdext`](#val-gcdext).

### <a name="val-halfgcd"></a>`halfgcd`

```sml
val halfgcd : PariGen.ctx -> args -> PariGen.gen
```

`halfgcd ctx args` invokes PARI/GP [`halfgcd`](#val-halfgcd) via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (halfgcd)`.

**Equivalents** PARI/GP [`halfgcd`](#val-halfgcd).

---

<sub>Generated by runedoc from lib/compat/pari/pari\_part1.sml; do not edit.</sub>
