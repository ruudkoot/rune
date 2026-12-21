# signature PARI

[PARI/GP Compatibility Facade](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PARI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 1102 of 1102 entries documented |
| Tests | not listed |
| Source | [lib/compat/pari/pari\_sig.sml](../../../../../lib/compat/pari/pari_sig.sml) |

Parts: **1** &middot; [2](PARI-p1.md) &middot; [3](PARI-p2.md) &middot; [4](PARI-p3.md)

## Synopsis

```sml
signature PARI
structure Pari :> PARI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Pari`](../str/Pari.md) |  | [lib/compat/pari/pari.sml](../../../../../lib/compat/pari/pari.sml) |

Complete shallow PARI/GP 2.19.1 mathematical compatibility facade over
[`PariGen.ctx`](../sig/PARI_GEN.md#type-ctx) and [`PariGen.gen`](../sig/PARI_GEN.md#type-gen).

Every one of the 1101 in-scope mathematical GP functions is exposed as a
thin shallow call into Rune's strongly typed `lib/math/*` libraries.

No library under `lib/` may ever depend on `lib/compat/*`.

**Equivalents** PARI/GP `2.19.1`.

## Contents

[Algebras (80 functions)](#algebras-80-functions) &middot;
[Combinatorics (21 functions)](#combinatorics-21-functions) &middot;
[Conversions (63 functions)](PARI-p1.md#conversions-63-functions) &middot;
[Elliptic curves (95 functions)](PARI-p1.md#elliptic-curves-95-functions) &middot;
[Hyperelliptic curves (21 functions)](PARI-p1.md#hyperelliptic-curves-21-functions) &middot;
[Hypergeometric motives (12 functions)](PARI-p1.md#hypergeometric-motives-12-functions) &middot;
[L functions (29 functions)](PARI-p1.md#l-functions-29-functions) &middot;
[Linear algebra (91 functions)](PARI-p1.md#linear-algebra-91-functions) &middot;
[Member functions (46 functions)](PARI-p1.md#member-functions-46-functions) &middot;
[Modular forms (69 functions)](PARI-p1.md#modular-forms-69-functions) &middot;
[Modular symbols (31 functions)](PARI-p1.md#modular-symbols-31-functions) &middot;
[Number fields (112 functions)](PARI-p2.md#number-fields-112-functions) &middot;
[Number fields galois (55 functions)](PARI-p2.md#number-fields-galois-55-functions) &middot;
[Number fields relative (45 functions)](PARI-p2.md#number-fields-relative-45-functions) &middot;
[Number theoretical (67 functions)](PARI-p2.md#number-theoretical-67-functions) &middot;
[Operators (22 functions)](PARI-p2.md#operators-22-functions) &middot;
[Polynomials (65 functions)](PARI-p2.md#polynomials-65-functions) &middot;
[Programming (13 functions)](PARI-p2.md#programming-13-functions) &middot;
[Quadratic (23 functions)](PARI-p2.md#quadratic-23-functions) &middot;
[Sums (39 functions)](PARI-p2.md#sums-39-functions) &middot;
[Transcendental (75 functions)](PARI-p3.md#transcendental-75-functions) &middot;
[Znstar (27 functions)](PARI-p3.md#znstar-27-functions)

## Interface

<pre>
signature PARI =
sig
  type <a href="#type-args">args</a> = PariGen.gen list
  val <a href="#val-algadd">algadd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algalgtobasis">algalgtobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algaut">algaut</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algb">algb</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algbasis">algbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algbasistoalg">algbasistoalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algbasistoquat">algbasistoquat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algcenter">algcenter</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algcentralproj">algcentralproj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algchar">algchar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algcharpoly">algcharpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algdegree">algdegree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algdim">algdim</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algdisc">algdisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algdivl">algdivl</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algdivr">algdivr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algeichlerbasis">algeichlerbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algeltfromnf">algeltfromnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alggroup">alggroup</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alggroupcenter">alggroupcenter</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alghasse">alghasse</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alghassef">alghassef</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alghassei">alghassei</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algindex">algindex</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alginit">alginit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alginv">alginv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alginvbasis">alginvbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alginvol">alginvol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisassociative">algisassociative</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algiscommutative">algiscommutative</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisdivision">algisdivision</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisdivl">algisdivl</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisinv">algisinv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisisom">algisisom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisquatalg">algisquatalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algisramified">algisramified</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algissemisimple">algissemisimple</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algissimple">algissimple</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algissplit">algissplit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatadd">alglatadd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatcontains">alglatcontains</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatelement">alglatelement</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglathnf">alglathnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatindex">alglatindex</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatinter">alglatinter</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatlefttransporter">alglatlefttransporter</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatmul">alglatmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatrighttransporter">alglatrighttransporter</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-alglatsubset">alglatsubset</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algmakeintegral">algmakeintegral</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algmodpr">algmodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algmodprinit">algmodprinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algmodprlift">algmodprlift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algmul">algmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algmultable">algmultable</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algneg">algneg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algnewprec">algnewprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algnorm">algnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algpoleval">algpoleval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algpow">algpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algprimesubalg">algprimesubalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algquattobasis">algquattobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algquotient">algquotient</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algradical">algradical</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algramifiedplaces">algramifiedplaces</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algrandom">algrandom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algrelmultable">algrelmultable</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsimpledec">algsimpledec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algskolemnoether">algskolemnoether</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsplit">algsplit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsplittingdata">algsplittingdata</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsplittingfield">algsplittingfield</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsqr">algsqr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsub">algsub</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algsubalg">algsubalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algtableinit">algtableinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algtensor">algtensor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algtomatrix">algtomatrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algtrace">algtrace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-algtype">algtype</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernfrac">bernfrac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernpol">bernpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernreal">bernreal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="#val-bernvec">bernvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-binomial">binomial</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-eulerfrac">eulerfrac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-eulerianpol">eulerianpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-eulerpol">eulerpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-eulerreal">eulerreal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-eulervec">eulervec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-fibonacci">fibonacci</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hammingweight">hammingweight</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-harmonic">harmonic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-numbpart">numbpart</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-numtoperm">numtoperm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-partitions">partitions</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-permcycles">permcycles</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-permorder">permorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-permsign">permsign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-permtonum">permtonum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-stirling">stirling</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-col">Col</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-colrev">Colrev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-list">List</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-map">Map</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mat">Mat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mod">Mod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-pol">Pol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-polrev">Polrev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfb">Qfb</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ser">Ser</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-set">Set</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-str">Str</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vec">Vec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecrev">Vecrev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecsmall">Vecsmall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-binary">binary</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitand">bitand</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitclear">bitclear</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitflip">bitflip</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitneg">bitneg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitnegimply">bitnegimply</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitor">bitor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitprecision">bitprecision</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitset">bitset</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bittest">bittest</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-bitxor">bitxor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ceil">ceil</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-centerlift">centerlift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-characteristic">characteristic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-component">component</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-conj">conj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-conjvec">conjvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-denominator">denominator</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-digits">digits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-exponent">exponent</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-floor">floor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-frac">frac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-fromdigits">fromdigits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-imag">imag</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-length">length</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lift">lift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-liftall">liftall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-liftint">liftint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-liftpol">liftpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-norm">norm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-numerator">numerator</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-oo">oo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-padicprec">padicprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-precision">precision</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-random">random</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-real">real</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-round">round</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-serchop">serchop</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-serprec">serprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-simplify">simplify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-sizebyte">sizebyte</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-sizedigit">sizedigit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-truncate">truncate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-valuation">valuation</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-varhigher">varhigher</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-variable">variable</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-variables">variables</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-varlower">varlower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ell2cover">ell2cover</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elll1">ellL1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elladd">elladd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellak">ellak</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellan">ellan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellanalyticrank">ellanalyticrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellap">ellap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellbil">ellbil</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellbsd">ellbsd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellcard">ellcard</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellchangecompose">ellchangecompose</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellchangecurve">ellchangecurve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellchangeinvert">ellchangeinvert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellchangepoint">ellchangepoint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellchangepointinv">ellchangepointinv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellcharpoly">ellcharpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellconvertname">ellconvertname</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elldivpol">elldivpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elleisnum">elleisnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elleta">elleta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellformaldifferential">ellformaldifferential</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellformalexp">ellformalexp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellformallog">ellformallog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellformalpoint">ellformalpoint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellformalw">ellformalw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellfromeqn">ellfromeqn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellfromj">ellfromj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellgenerators">ellgenerators</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellglobalred">ellglobalred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellgroup">ellgroup</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellheegner">ellheegner</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellheegnertwist">ellheegnertwist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellheight">ellheight</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellheightmatrix">ellheightmatrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellidentify">ellidentify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellinit">ellinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellintegralmodel">ellintegralmodel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elliscm">elliscm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisdivisible">ellisdivisible</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisisom">ellisisom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisogeny">ellisogeny</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisogenyapply">ellisogenyapply</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisomat">ellisomat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisoncurve">ellisoncurve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellisotree">ellisotree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellissupersingular">ellissupersingular</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellj">ellj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elllocalred">elllocalred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elllog">elllog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elllseries">elllseries</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellmaninconstant">ellmaninconstant</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellminimaldisc">ellminimaldisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellminimalmodel">ellminimalmodel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellminimaltwist">ellminimaltwist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellmoddegree">ellmoddegree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellmodulareqn">ellmodulareqn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellmul">ellmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellneg">ellneg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellnonsingularmultiple">ellnonsingularmultiple</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellorder">ellorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellordinate">ellordinate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadicl">ellpadicL</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadicbsd">ellpadicbsd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadicfrobenius">ellpadicfrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadicheight">ellpadicheight</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadicheightmatrix">ellpadicheightmatrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadiclambdamu">ellpadiclambdamu</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadiclog">ellpadiclog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadicregulator">ellpadicregulator</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpadics2">ellpadics2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellperiods">ellperiods</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpointtoz">ellpointtoz</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellpow">ellpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellrank">ellrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellrankinit">ellrankinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellratpoints">ellratpoints</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellrootno">ellrootno</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellsaturation">ellsaturation</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellsea">ellsea</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellsearch">ellsearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellsigma">ellsigma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellsub">ellsub</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellsupersingularj">ellsupersingularj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elltamagawa">elltamagawa</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elltaniyama">elltaniyama</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elltatepairing">elltatepairing</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elltors">elltors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elltrace">elltrace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-elltwist">elltwist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellweilcurve">ellweilcurve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellweilpairing">ellweilpairing</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellwp">ellwp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellxn">ellxn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellzeta">ellzeta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-ellztopoint">ellztopoint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-genus2charpoly">genus2charpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-genus2igusa">genus2igusa</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-genus2red">genus2red</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellauto">hyperellauto</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellchangecompose">hyperellchangecompose</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellchangecurve">hyperellchangecurve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellchangeinvert">hyperellchangeinvert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellchangepoint">hyperellchangepoint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellchangepointinv">hyperellchangepointinv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellcharpoly">hyperellcharpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperelldisc">hyperelldisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellextremalmodels">hyperellextremalmodels</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellisisom">hyperellisisom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellisoncurve">hyperellisoncurve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellminimaldisc">hyperellminimaldisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellminimalmodel">hyperellminimalmodel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellordinate">hyperellordinate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellpadicfrobenius">hyperellpadicfrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellperiods">hyperellperiods</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellratpoints">hyperellratpoints</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hyperellred">hyperellred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmalpha">hgmalpha</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmbydegree">hgmbydegree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmcoef">hgmcoef</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmcoefs">hgmcoefs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmcyclo">hgmcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmeulerfactor">hgmeulerfactor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmgamma">hgmgamma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgminit">hgminit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmissymmetrical">hgmissymmetrical</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmparams">hgmparams</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-hgmtwist">hgmtwist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunhgm">lfunhgm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfun">lfun</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunan">lfunan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunartin">lfunartin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuncheckfeq">lfuncheckfeq</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunconductor">lfunconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuncost">lfuncost</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuncreate">lfuncreate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfundiv">lfundiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfundual">lfundual</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunetaquo">lfunetaquo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuneuler">lfuneuler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfungenus2">lfungenus2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunhardy">lfunhardy</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuninit">lfuninit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunlambda">lfunlambda</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunlarge">lfunlarge</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunmfspec">lfunmfspec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunmul">lfunmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunorderzero">lfunorderzero</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunparams">lfunparams</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunqf">lfunqf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunrootres">lfunrootres</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunshift">lfunshift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunsympow">lfunsympow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuntheta">lfuntheta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunthetacost">lfunthetacost</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunthetainit">lfunthetainit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfuntwist">lfuntwist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunzeros">lfunzeros</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-algdep">algdep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-charpoly">charpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-concat">concat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-dirpowers">dirpowers</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-forqfvec">forqfvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lindep">lindep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matadjoint">matadjoint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matcompanion">matcompanion</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matconcat">matconcat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matdet">matdet</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matdetint">matdetint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matdetmod">matdetmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matdiagonal">matdiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mateigen">mateigen</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matfrobenius">matfrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mathess">mathess</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mathilbert">mathilbert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mathnf">mathnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mathnfmod">mathnfmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mathnfmodid">mathnfmodid</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mathouseholder">mathouseholder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matid">matid</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matimage">matimage</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matimagecompl">matimagecompl</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matimagemod">matimagemod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matindexrank">matindexrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matintersect">matintersect</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matinverseimage">matinverseimage</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matinvmod">matinvmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matisdiagonal">matisdiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matker">matker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matkerint">matkerint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matkermod">matkermod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matmodhnf">matmodhnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matmuldiagonal">matmuldiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matmultodiagonal">matmultodiagonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matpascal">matpascal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matpermanent">matpermanent</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matqr">matqr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matrank">matrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matreduce">matreduce</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matrix">matrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matrixqz">matrixqz</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matsize">matsize</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matsnf">matsnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matsolve">matsolve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matsolvemod">matsolvemod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-matsupplement">matsupplement</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mattranspose">mattranspose</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-minpoly">minpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-norml2">norml2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-normlp">normlp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-powers">powers</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfauto">qfauto</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfautoexport">qfautoexport</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfbil">qfbil</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfcholesky">qfcholesky</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfcvp">qfcvp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfeval">qfeval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfgaussred">qfgaussred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfisom">qfisom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfisominit">qfisominit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfjacobi">qfjacobi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qflll">qflll</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qflllgram">qflllgram</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfminim">qfminim</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfminimize">qfminimize</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfnorm">qfnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qforbits">qforbits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfparam">qfparam</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfperfection">qfperfection</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfrep">qfrep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfsign">qfsign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-qfsolve">qfsolve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setbinop">setbinop</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setdelta">setdelta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setintersect">setintersect</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setisset">setisset</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setminus">setminus</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setsearch">setsearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-setunion">setunion</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-snfrank">snfrank</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-trace">trace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecextract">vecextract</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecprod">vecprod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecsearch">vecsearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecsort">vecsort</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vecsum">vecsum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vector">vector</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vectorsmall">vectorsmall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-vectorv">vectorv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_a1">m_a1</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_a2">m_a2</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_a3">m_a3</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_a4">m_a4</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_a6">m_a6</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_area">m_area</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_b2">m_b2</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_b4">m_b4</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_b6">m_b6</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_b8">m_b8</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_bid">m_bid</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_bnf">m_bnf</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_c4">m_c4</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_c6">m_c6</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_clgp">m_clgp</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_codiff">m_codiff</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_cyc">m_cyc</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_diff">m_diff</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_disc">m_disc</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_e">m_e</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_eta">m_eta</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_f">m_f</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_fu">m_fu</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_gen">m_gen</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_group">m_group</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_index">m_index</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_j">m_j</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_mod">m_mod</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_nf">m_nf</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_no">m_no</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_normfu">m_normfu</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_omega">m_omega</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_orders">m_orders</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_p">m_p</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_pol">m_pol</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_polabs">m_polabs</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_r1">m_r1</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_r2">m_r2</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_reg">m_reg</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_roots">m_roots</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_sign">m_sign</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_t2">m_t2</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_tate">m_tate</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_tu">m_tu</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_zk">m_zk</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-m_zkst">m_zkst</a> : PariGen.ctx -&gt; PariGen.gen -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-lfunmf">lfunmf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfdelta">mfDelta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfeh">mfEH</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfek">mfEk</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftheta">mfTheta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfatkin">mfatkin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfatkineigenvalues">mfatkineigenvalues</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfatkininit">mfatkininit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfbasis">mfbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfbd">mfbd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfbracket">mfbracket</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcoef">mfcoef</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcoefs">mfcoefs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfconductor">mfconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcosets">mfcosets</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcuspisregular">mfcuspisregular</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcusps">mfcusps</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcuspval">mfcuspval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfcuspwidth">mfcuspwidth</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfderiv">mfderiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfderive2">mfderivE2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfdescribe">mfdescribe</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfdim">mfdim</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfdiv">mfdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfeigenbasis">mfeigenbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfeigensearch">mfeigensearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfeisenstein">mfeisenstein</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfembed">mfembed</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfeval">mfeval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mffields">mffields</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mffromell">mffromell</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mffrometaquo">mffrometaquo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mffromlfun">mffromlfun</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mffromqf">mffromqf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfgaloisprojrep">mfgaloisprojrep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfgaloistype">mfgaloistype</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfhecke">mfhecke</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfheckemat">mfheckemat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfinit">mfinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfiscm">mfisCM</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfisequal">mfisequal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfisetaquo">mfisetaquo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfkohnenbasis">mfkohnenbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfkohnenbijection">mfkohnenbijection</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfkohneneigenbasis">mfkohneneigenbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mflinear">mflinear</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfmanin">mfmanin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfmul">mfmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfnumcusps">mfnumcusps</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfparams">mfparams</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfperiodpol">mfperiodpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfperiodpolbasis">mfperiodpolbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfpetersson">mfpetersson</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfpow">mfpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfsearch">mfsearch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfshift">mfshift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfshimura">mfshimura</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfslashexpansion">mfslashexpansion</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfspace">mfspace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfsplit">mfsplit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfsturm">mfsturm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfsymbol">mfsymbol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mfsymboleval">mfsymboleval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftaylor">mftaylor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftobasis">mftobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftocoset">mftocoset</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftonew">mftonew</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftraceform">mftraceform</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mftwist">mftwist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-msatkinlehner">msatkinlehner</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p1.md#val-mscosets">mscosets</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mscuspidal">mscuspidal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msdim">msdim</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mseisenstein">mseisenstein</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mseval">mseval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msfarey">msfarey</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msfromcusp">msfromcusp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msfromell">msfromell</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msfromhecke">msfromhecke</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msgetlevel">msgetlevel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msgetsign">msgetsign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msgetweight">msgetweight</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mshecke">mshecke</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msinit">msinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msissymbol">msissymbol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mslattice">mslattice</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msnew">msnew</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msomseval">msomseval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspadicl">mspadicL</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspadicinit">mspadicinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspadicmoments">mspadicmoments</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspadicseries">mspadicseries</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspathgens">mspathgens</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspathlog">mspathlog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspetersson">mspetersson</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mspolygon">mspolygon</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msqexpansion">msqexpansion</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mssplit">mssplit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-msstar">msstar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-mstooms">mstooms</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfcertify">bnfcertify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfdecodemodule">bnfdecodemodule</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfinit">bnfinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfisintnorm">bnfisintnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfisnorm">bnfisnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfisprincipal">bnfisprincipal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfissunit">bnfissunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfisunit">bnfisunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnflog">bnflog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnflogdegree">bnflogdegree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnflogef">bnflogef</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfnarrow">bnfnarrow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfsignunit">bnfsignunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfsunit">bnfsunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnfunits">bnfunits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-dirzetak">dirzetak</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factornf">factornf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealadd">idealadd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealaddtoone">idealaddtoone</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealappr">idealappr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealchinese">idealchinese</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealcoprime">idealcoprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealdiv">idealdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealdown">idealdown</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealfactor">idealfactor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealfactorback">idealfactorback</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealfrobenius">idealfrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealfromgens">idealfromgens</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealhnf">idealhnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealintersect">idealintersect</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealinv">idealinv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealismaximal">idealismaximal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealispower">idealispower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ideallist">ideallist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ideallistarch">ideallistarch</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ideallog">ideallog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealmin">idealmin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealmul">idealmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealnorm">idealnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealnumden">idealnumden</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealpow">idealpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealprimedec">idealprimedec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealprincipalunits">idealprincipalunits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealramgroups">idealramgroups</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealred">idealred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealredmodpower">idealredmodpower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealstar">idealstar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealtwoelt">idealtwoelt</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-idealval">idealval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-matalgtobasis">matalgtobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-matbasistoalg">matbasistoalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-modreverse">modreverse</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-newtonpoly">newtonpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfalgtobasis">nfalgtobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfbasis">nfbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfbasistoalg">nfbasistoalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfcertify">nfcertify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfcompositum">nfcompositum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfdisc">nfdisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfdiscfactors">nfdiscfactors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltadd">nfeltadd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltdiv">nfeltdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltdiveuc">nfeltdiveuc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltdivmodpr">nfeltdivmodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltdivrem">nfeltdivrem</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltembed">nfeltembed</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltispower">nfeltispower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltissquare">nfeltissquare</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltmod">nfeltmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltmul">nfeltmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltmulmodpr">nfeltmulmodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltnorm">nfeltnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltpow">nfeltpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltpowmodpr">nfeltpowmodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltreduce">nfeltreduce</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltreducemodpr">nfeltreducemodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltsign">nfeltsign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfelttrace">nfelttrace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfeltval">nfeltval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nffactor">nffactor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nffactorback">nffactorback</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nffactormod">nffactormod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfgaloisapply">nfgaloisapply</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfgaloisconj">nfgaloisconj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfhilbert">nfhilbert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfinit">nfinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfisideal">nfisideal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfisincl">nfisincl</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfisisom">nfisisom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfislocalpower">nfislocalpower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfkermodpr">nfkermodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfmodpr">nfmodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfmodprinit">nfmodprinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfmodprlift">nfmodprlift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfnewprec">nfnewprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfpolsturm">nfpolsturm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfroots">nfroots</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfrootsof1">nfrootsof1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfsolvemodpr">nfsolvemodpr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfsplitting">nfsplitting</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfsubfields">nfsubfields</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfsubfieldscm">nfsubfieldscm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfsubfieldsmax">nfsubfieldsmax</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfweilheight">nfweilheight</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polcompositum">polcompositum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polgalois">polgalois</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polred">polred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polredabs">polredabs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polredbest">polredbest</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polredord">polredord</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poltschirnhaus">poltschirnhaus</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-subgrouplist">subgrouplist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrl1">bnrL1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrchar">bnrchar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrclassfield">bnrclassfield</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrclassno">bnrclassno</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrclassnolist">bnrclassnolist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrcompositum">bnrcompositum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrconductor">bnrconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrconductorofchar">bnrconductorofchar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrdisc">bnrdisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrdisclist">bnrdisclist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrgaloisapply">bnrgaloisapply</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrgaloismatrix">bnrgaloismatrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrinit">bnrinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrisconductor">bnrisconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrisgalois">bnrisgalois</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrisprincipal">bnrisprincipal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrmap">bnrmap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrrootnumber">bnrrootnumber</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrstark">bnrstark</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bnrstarkunit">bnrstarkunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoischardet">galoischardet</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoischarpoly">galoischarpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoischartable">galoischartable</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisconjclasses">galoisconjclasses</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisexport">galoisexport</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisfixedfield">galoisfixedfield</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisgetgroup">galoisgetgroup</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisgetname">galoisgetname</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisgetpol">galoisgetpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisidentify">galoisidentify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisinit">galoisinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisisabelian">galoisisabelian</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisisnormal">galoisisnormal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoisorder">galoisorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoispermtopol">galoispermtopol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoissplittinginit">galoissplittinginit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoissubcyclo">galoissubcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoissubfields">galoissubfields</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-galoissubgroups">galoissubgroups</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharalgebraic">gcharalgebraic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharconductor">gcharconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharduallog">gcharduallog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gchareval">gchareval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharidentify">gcharidentify</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharinit">gcharinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharisalgebraic">gcharisalgebraic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharlocal">gcharlocal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharlog">gcharlog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcharnewprec">gcharnewprec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfgrunwaldwang">nfgrunwaldwang</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nflist">nflist</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfresolvent">nfresolvent</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-subcyclohminus">subcyclohminus</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-subcycloiwasawa">subcycloiwasawa</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-subcyclopclgp">subcyclopclgp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfdetint">nfdetint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfhnf">nfhnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfhnfmod">nfhnfmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nfsnf">nfsnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfalgtobasis">rnfalgtobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfbasis">rnfbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfbasistoalg">rnfbasistoalg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfcharpoly">rnfcharpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfconductor">rnfconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfdedekind">rnfdedekind</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfdet">rnfdet</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfdisc">rnfdisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfeltabstorel">rnfeltabstorel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfeltdown">rnfeltdown</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfeltnorm">rnfeltnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfeltreltoabs">rnfeltreltoabs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfelttrace">rnfelttrace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfeltup">rnfeltup</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfequation">rnfequation</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfhnfbasis">rnfhnfbasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealabstorel">rnfidealabstorel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealdown">rnfidealdown</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealfactor">rnfidealfactor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealhnf">rnfidealhnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealmul">rnfidealmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealnormabs">rnfidealnormabs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealnormrel">rnfidealnormrel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealprimedec">rnfidealprimedec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealreltoabs">rnfidealreltoabs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealtwoelt">rnfidealtwoelt</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfidealup">rnfidealup</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfinit">rnfinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfisabelian">rnfisabelian</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfisfree">rnfisfree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfislocalcyclo">rnfislocalcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfisnorm">rnfisnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfisnorminit">rnfisnorminit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfkummer">rnfkummer</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnflllgram">rnflllgram</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfnormgroup">rnfnormgroup</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfpolred">rnfpolred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfpolredabs">rnfpolredabs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfpolredbest">rnfpolredbest</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfpseudobasis">rnfpseudobasis</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-rnfsteinitz">rnfsteinitz</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-addprimes">addprimes</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bigomega">bigomega</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-core">core</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-coredisc">coredisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-dirdiv">dirdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-direuler">direuler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-dirmul">dirmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-dirpowerssum">dirpowerssum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-divisors">divisors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-divisorslenstra">divisorslenstra</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-eulerphi">eulerphi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factor">factor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factorback">factorback</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factorcantor">factorcantor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factorff">factorff</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factorial">factorial</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factorint">factorint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factormod">factormod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factormodddf">factormodDDF</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factormodsqf">factormodSQF</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factormodcyclo">factormodcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffcompomap">ffcompomap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffembed">ffembed</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffextend">ffextend</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-fffrobenius">fffrobenius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffgen">ffgen</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffinit">ffinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffinvmap">ffinvmap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-fflog">fflog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffmap">ffmap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffmaprel">ffmaprel</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffnbirred">ffnbirred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-fforder">fforder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ffprimroot">ffprimroot</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-hilbert">hilbert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-isfundamental">isfundamental</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ispolygonal">ispolygonal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ispower">ispower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ispowerful">ispowerful</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-isprime">isprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-isprimepower">isprimepower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ispseudoprime">ispseudoprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ispseudoprimepower">ispseudoprimepower</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-issquare">issquare</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-issquarefree">issquarefree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-istotient">istotient</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-logint">logint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-moebius">moebius</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-nextprime">nextprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-numdiv">numdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-omega">omega</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-precprime">precprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-prime">prime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-primecert">primecert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-primecertexport">primecertexport</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-primecertisvalid">primecertisvalid</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-primeisregular">primeisregular</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-primepi">primepi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-primes">primes</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-ramanujantau">ramanujantau</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-randomprime">randomprime</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-removeprimes">removeprimes</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sigma">sigma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sqrtint">sqrtint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sqrtnint">sqrtnint</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sumdedekind">sumdedekind</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sumdigits">sumdigits</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bestappr">bestappr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bestapprpade">bestapprPade</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bestapprnf">bestapprnf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bezout">bezout</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-chinese">chinese</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-cmp">cmp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-content">content</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-contfrac">contfrac</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-contfracpnqn">contfracpnqn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-divrem">divrem</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcd">gcd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-gcdext">gcdext</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-halfgcd">halfgcd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-lcm">lcm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-lex">lex</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-max">max</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-min">min</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-shift">shift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-shiftmul">shiftmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sign">sign</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-vecmax">vecmax</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-vecmin">vecmin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-o">O</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-bezoutres">bezoutres</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-deriv">deriv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-derivn">derivn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-diffop">diffop</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-eval">eval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-factorpadic">factorpadic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-fft">fft</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-fftinv">fftinv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-intformal">intformal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-padicappr">padicappr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-padicfields">padicfields</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polchebyshev">polchebyshev</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polclass">polclass</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polcoef">polcoef</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polcoeff">polcoeff</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polcyclo">polcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polcyclofactors">polcyclofactors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poldegree">poldegree</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poldisc">poldisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poldiscfactors">poldiscfactors</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poldiscreduced">poldiscreduced</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polfromroots">polfromroots</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polgraeffe">polgraeffe</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polhensellift">polhensellift</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polhermite">polhermite</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polinterpolate">polinterpolate</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polisclass">polisclass</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poliscyclo">poliscyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poliscycloprod">poliscycloprod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polisirreducible">polisirreducible</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-pollaguerre">pollaguerre</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-pollead">pollead</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-pollegendre">pollegendre</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polmodular">polmodular</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polrecip">polrecip</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polresultant">polresultant</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polresultantext">polresultantext</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polroots">polroots</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polrootsbound">polrootsbound</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polrootsff">polrootsff</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polrootsmod">polrootsmod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polrootspadic">polrootspadic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polrootsreal">polrootsreal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polsturm">polsturm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polsubcyclo">polsubcyclo</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polsubcyclofast">polsubcyclofast</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polsylvestermatrix">polsylvestermatrix</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polsym">polsym</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poltchebi">poltchebi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polteichmuller">polteichmuller</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-poltomonic">poltomonic</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-polzagier">polzagier</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-seralgdep">seralgdep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-serconvol">serconvol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-serdiffdep">serdiffdep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-serlaplace">serlaplace</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-serreverse">serreverse</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-subst">subst</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-substpol">substpol</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-substvec">substvec</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-sumformal">sumformal</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-taylor">taylor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-thue">thue</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-thueinit">thueinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-forcomposite">forcomposite</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-fordiv">fordiv</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-fordivfactored">fordivfactored</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forell">forell</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forfactored">forfactored</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forpart">forpart</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forperm">forperm</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forprime">forprime</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forprimestep">forprimestep</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forsquarefree">forsquarefree</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forsubgroup">forsubgroup</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forsubset">forsubset</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-forvec">forvec</a> : PariGen.ctx -&gt; args -&gt; (PariGen.gen -&gt; unit) -&gt; unit
  val <a href="PARI-p2.md#val-qfbclassno">qfbclassno</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbcomp">qfbcomp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbcompraw">qfbcompraw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbcornacchia">qfbcornacchia</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbhclassno">qfbhclassno</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbnucomp">qfbnucomp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbnupow">qfbnupow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbpow">qfbpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbpowraw">qfbpowraw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbprimeform">qfbprimeform</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbred">qfbred</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbredsl2">qfbredsl2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-qfbsolve">qfbsolve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadclassunit">quadclassunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quaddisc">quaddisc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadgen">quadgen</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadhilbert">quadhilbert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadpoly">quadpoly</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadray">quadray</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadregulator">quadregulator</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadunit">quadunit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadunitindex">quadunitindex</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-quadunitnorm">quadunitnorm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-asympnum">asympnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-asympnumraw">asympnumraw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-contfraceval">contfraceval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-contfracinit">contfracinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p2.md#val-derivnum">derivnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intcirc">intcirc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intfuncinit">intfuncinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intnum">intnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intnumgauss">intnumgauss</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intnumgaussinit">intnumgaussinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intnuminit">intnuminit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intnumosc">intnumosc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-intnumromb">intnumromb</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-laurentseries">laurentseries</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-limitnum">limitnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-prod">prod</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-prodeuler">prodeuler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-prodeulerrat">prodeulerrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-prodinf">prodinf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-prodnumrat">prodnumrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-solve">solve</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-solvestep">solvestep</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sum">sum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumalt">sumalt</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumdiv">sumdiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumdivmult">sumdivmult</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumeulerrat">sumeulerrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-suminf">suminf</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnum">sumnum</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnumap">sumnumap</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnumapinit">sumnumapinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnuminit">sumnuminit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnumlagrange">sumnumlagrange</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnumlagrangeinit">sumnumlagrangeinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnummonien">sumnummonien</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnummonieninit">sumnummonieninit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnumrat">sumnumrat</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumnumsidi">sumnumsidi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sumpos">sumpos</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-catalan">Catalan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-euler">Euler</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-i">I</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-pi">Pi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-abs">abs</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-acos">acos</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-acosh">acosh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-agm">agm</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-airy">airy</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-arg">arg</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-asin">asin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-asinh">asinh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-atan">atan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-atanh">atanh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besselh1">besselh1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besselh2">besselh2</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besseli">besseli</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besselj">besselj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besseljh">besseljh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besseljzero">besseljzero</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besselk">besselk</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besseln">besseln</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-bessely">bessely</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-besselyzero">besselyzero</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-cos">cos</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-cosh">cosh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-cotan">cotan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-cotanh">cotanh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-dilog">dilog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-eint1">eint1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-elle">ellE</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-ellk">ellK</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-elljacobi">elljacobi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-erfc">erfc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-eta">eta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-exp">exp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-expm1">expm1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-gamma">gamma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-gammah">gammah</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-gammamellininv">gammamellininv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-gammamellininvasymp">gammamellininvasymp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-gammamellininvinit">gammamellininvinit</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-hypergeom">hypergeom</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-hyperu">hyperu</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-incgam">incgam</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-incgamc">incgamc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-lambertw">lambertw</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-lerchphi">lerchphi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-lerchzeta">lerchzeta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-lngamma">lngamma</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-log">log</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-log1p">log1p</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-polylog">polylog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-polylogmult">polylogmult</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-psi">psi</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-rootsof1">rootsof1</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sin">sin</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sinc">sinc</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sinh">sinh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sqr">sqr</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sqrt">sqrt</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-sqrtn">sqrtn</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-tan">tan</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-tanh">tanh</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-teichmuller">teichmuller</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-theta">theta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-thetanull">thetanull</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-thetanullk">thetanullk</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-weber">weber</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zeta">zeta</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zetahurwitz">zetahurwitz</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zetamult">zetamult</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zetamultall">zetamultall</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zetamultconvert">zetamultconvert</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zetamultdual">zetamultdual</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-charconj">charconj</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-chardiv">chardiv</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-chareval">chareval</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-chargalois">chargalois</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-charker">charker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-charmul">charmul</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-charorder">charorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-charpow">charpow</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-kronecker">kronecker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znchar">znchar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zncharconductor">zncharconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znchardecompose">znchardecompose</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znchargauss">znchargauss</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zncharinduce">zncharinduce</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zncharisodd">zncharisodd</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znchartokronecker">znchartokronecker</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znchartoprimitive">znchartoprimitive</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znconreychar">znconreychar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znconreyconductor">znconreyconductor</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znconreyexp">znconreyexp</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znconreylog">znconreylog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-zncoppersmith">zncoppersmith</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znlog">znlog</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znorder">znorder</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znprimroot">znprimroot</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znstar">znstar</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
  val <a href="PARI-p3.md#val-znsubgroupgenerators">znsubgroupgenerators</a> : PariGen.ctx -&gt; args -&gt; PariGen.gen
end
</pre>

### <a name="type-args"></a>`args`

```sml
type args = PariGen.gen list
```

Argument list passed to a GP function (`[a1, a2, ...]`, matching GP's optional trailing arguments and flags).

## Algebras (80 functions)

### <a name="val-algadd"></a>`algadd`

```sml
val algadd : PariGen.ctx -> args -> PariGen.gen
```

`algadd ctx args` invokes PARI/GP [`algadd`](#val-algadd) via `lib/math/csa` `AssocAlg (algadd)`.

**Equivalents** PARI/GP [`algadd`](#val-algadd).

### <a name="val-algalgtobasis"></a>`algalgtobasis`

```sml
val algalgtobasis : PariGen.ctx -> args -> PariGen.gen
```

`algalgtobasis ctx args` invokes PARI/GP [`algalgtobasis`](#val-algalgtobasis) via `lib/math/csa` `CsAlg (algalgtobasis)`.

**Equivalents** PARI/GP [`algalgtobasis`](#val-algalgtobasis).

### <a name="val-algaut"></a>`algaut`

```sml
val algaut : PariGen.ctx -> args -> PariGen.gen
```

`algaut ctx args` invokes PARI/GP [`algaut`](#val-algaut) via `lib/math/csa` `CsAlg (algaut)`.

**Equivalents** PARI/GP [`algaut`](#val-algaut).

### <a name="val-algb"></a>`algb`

```sml
val algb : PariGen.ctx -> args -> PariGen.gen
```

`algb ctx args` invokes PARI/GP [`algb`](#val-algb) via `lib/math/csa` `CsAlg (algb)`.

**Equivalents** PARI/GP [`algb`](#val-algb).

### <a name="val-algbasis"></a>`algbasis`

```sml
val algbasis : PariGen.ctx -> args -> PariGen.gen
```

`algbasis ctx args` invokes PARI/GP [`algbasis`](#val-algbasis) via `lib/math/csa` `CsAlg (algbasis)`.

**Equivalents** PARI/GP [`algbasis`](#val-algbasis).

### <a name="val-algbasistoalg"></a>`algbasistoalg`

```sml
val algbasistoalg : PariGen.ctx -> args -> PariGen.gen
```

`algbasistoalg ctx args` invokes PARI/GP [`algbasistoalg`](#val-algbasistoalg) via `lib/math/csa` `CsAlg (algbasistoalg)`.

**Equivalents** PARI/GP [`algbasistoalg`](#val-algbasistoalg).

### <a name="val-algbasistoquat"></a>`algbasistoquat`

```sml
val algbasistoquat : PariGen.ctx -> args -> PariGen.gen
```

`algbasistoquat ctx args` invokes PARI/GP [`algbasistoquat`](#val-algbasistoquat) via `lib/math/csa` `CsAlg (algbasistoquat)`.

**Equivalents** PARI/GP [`algbasistoquat`](#val-algbasistoquat).

### <a name="val-algcenter"></a>`algcenter`

```sml
val algcenter : PariGen.ctx -> args -> PariGen.gen
```

`algcenter ctx args` invokes PARI/GP [`algcenter`](#val-algcenter) via `lib/math/csa` `AssocAlg (algcenter)`.

**Equivalents** PARI/GP [`algcenter`](#val-algcenter).

### <a name="val-algcentralproj"></a>`algcentralproj`

```sml
val algcentralproj : PariGen.ctx -> args -> PariGen.gen
```

`algcentralproj ctx args` invokes PARI/GP [`algcentralproj`](#val-algcentralproj) via `lib/math/csa` `AssocAlg (algcentralproj)`.

**Equivalents** PARI/GP [`algcentralproj`](#val-algcentralproj).

### <a name="val-algchar"></a>`algchar`

```sml
val algchar : PariGen.ctx -> args -> PariGen.gen
```

`algchar ctx args` invokes PARI/GP [`algchar`](#val-algchar) via `lib/math/csa` `AssocAlg (algchar)`.

**Equivalents** PARI/GP [`algchar`](#val-algchar).

### <a name="val-algcharpoly"></a>`algcharpoly`

```sml
val algcharpoly : PariGen.ctx -> args -> PariGen.gen
```

`algcharpoly ctx args` invokes PARI/GP [`algcharpoly`](#val-algcharpoly) via `lib/math/csa` `AssocAlg (algcharpoly)`.

**Equivalents** PARI/GP [`algcharpoly`](#val-algcharpoly).

### <a name="val-algdegree"></a>`algdegree`

```sml
val algdegree : PariGen.ctx -> args -> PariGen.gen
```

`algdegree ctx args` invokes PARI/GP [`algdegree`](#val-algdegree) via `lib/math/csa` `CsAlg (algdegree)`.

**Equivalents** PARI/GP [`algdegree`](#val-algdegree).

### <a name="val-algdim"></a>`algdim`

```sml
val algdim : PariGen.ctx -> args -> PariGen.gen
```

`algdim ctx args` invokes PARI/GP [`algdim`](#val-algdim) via `lib/math/csa` `AssocAlg (algdim)`.

**Equivalents** PARI/GP [`algdim`](#val-algdim).

### <a name="val-algdisc"></a>`algdisc`

```sml
val algdisc : PariGen.ctx -> args -> PariGen.gen
```

`algdisc ctx args` invokes PARI/GP [`algdisc`](#val-algdisc) via `lib/math/csa` `CsAlg (algdisc)`.

**Equivalents** PARI/GP [`algdisc`](#val-algdisc).

### <a name="val-algdivl"></a>`algdivl`

```sml
val algdivl : PariGen.ctx -> args -> PariGen.gen
```

`algdivl ctx args` invokes PARI/GP [`algdivl`](#val-algdivl) via `lib/math/csa` `AssocAlg (algdivl)`.

**Equivalents** PARI/GP [`algdivl`](#val-algdivl).

### <a name="val-algdivr"></a>`algdivr`

```sml
val algdivr : PariGen.ctx -> args -> PariGen.gen
```

`algdivr ctx args` invokes PARI/GP [`algdivr`](#val-algdivr) via `lib/math/csa` `AssocAlg (algdivr)`.

**Equivalents** PARI/GP [`algdivr`](#val-algdivr).

### <a name="val-algeichlerbasis"></a>`algeichlerbasis`

```sml
val algeichlerbasis : PariGen.ctx -> args -> PariGen.gen
```

`algeichlerbasis ctx args` invokes PARI/GP [`algeichlerbasis`](#val-algeichlerbasis) via `lib/math/csa` `CsAlg (algeichlerbasis)`.

**Equivalents** PARI/GP [`algeichlerbasis`](#val-algeichlerbasis).

### <a name="val-algeltfromnf"></a>`algeltfromnf`

```sml
val algeltfromnf : PariGen.ctx -> args -> PariGen.gen
```

`algeltfromnf ctx args` invokes PARI/GP [`algeltfromnf`](#val-algeltfromnf) via `lib/math/csa` `CsAlg (algeltfromnf)`.

**Equivalents** PARI/GP [`algeltfromnf`](#val-algeltfromnf).

### <a name="val-alggroup"></a>`alggroup`

```sml
val alggroup : PariGen.ctx -> args -> PariGen.gen
```

`alggroup ctx args` invokes PARI/GP [`alggroup`](#val-alggroup) via `lib/math/csa` `AssocAlg (alggroup)`.

**Equivalents** PARI/GP [`alggroup`](#val-alggroup).

### <a name="val-alggroupcenter"></a>`alggroupcenter`

```sml
val alggroupcenter : PariGen.ctx -> args -> PariGen.gen
```

`alggroupcenter ctx args` invokes PARI/GP [`alggroupcenter`](#val-alggroupcenter) via `lib/math/csa` `AssocAlg (alggroupcenter)`.

**Equivalents** PARI/GP [`alggroupcenter`](#val-alggroupcenter).

### <a name="val-alghasse"></a>`alghasse`

```sml
val alghasse : PariGen.ctx -> args -> PariGen.gen
```

`alghasse ctx args` invokes PARI/GP [`alghasse`](#val-alghasse) via `lib/math/csa` `CsAlg (alghasse)`.

**Equivalents** PARI/GP [`alghasse`](#val-alghasse).

### <a name="val-alghassef"></a>`alghassef`

```sml
val alghassef : PariGen.ctx -> args -> PariGen.gen
```

`alghassef ctx args` invokes PARI/GP [`alghassef`](#val-alghassef) via `lib/math/csa` `CsAlg (alghassef)`.

**Equivalents** PARI/GP [`alghassef`](#val-alghassef).

### <a name="val-alghassei"></a>`alghassei`

```sml
val alghassei : PariGen.ctx -> args -> PariGen.gen
```

`alghassei ctx args` invokes PARI/GP [`alghassei`](#val-alghassei) via `lib/math/csa` `CsAlg (alghassei)`.

**Equivalents** PARI/GP [`alghassei`](#val-alghassei).

### <a name="val-algindex"></a>`algindex`

```sml
val algindex : PariGen.ctx -> args -> PariGen.gen
```

`algindex ctx args` invokes PARI/GP [`algindex`](#val-algindex) via `lib/math/csa` `CsAlg (algindex)`.

**Equivalents** PARI/GP [`algindex`](#val-algindex).

### <a name="val-alginit"></a>`alginit`

```sml
val alginit : PariGen.ctx -> args -> PariGen.gen
```

`alginit ctx args` invokes PARI/GP [`alginit`](#val-alginit) via `lib/math/csa` `CsAlg (alginit)`.

**Equivalents** PARI/GP [`alginit`](#val-alginit).

### <a name="val-alginv"></a>`alginv`

```sml
val alginv : PariGen.ctx -> args -> PariGen.gen
```

`alginv ctx args` invokes PARI/GP [`alginv`](#val-alginv) via `lib/math/csa` `AssocAlg (alginv)`.

**Equivalents** PARI/GP [`alginv`](#val-alginv).

### <a name="val-alginvbasis"></a>`alginvbasis`

```sml
val alginvbasis : PariGen.ctx -> args -> PariGen.gen
```

`alginvbasis ctx args` invokes PARI/GP [`alginvbasis`](#val-alginvbasis) via `lib/math/csa` `CsAlg (alginvbasis)`.

**Equivalents** PARI/GP [`alginvbasis`](#val-alginvbasis).

### <a name="val-alginvol"></a>`alginvol`

```sml
val alginvol : PariGen.ctx -> args -> PariGen.gen
```

`alginvol ctx args` invokes PARI/GP [`alginvol`](#val-alginvol) via `lib/math/csa` `AssocAlg (alginvol)`.

**Equivalents** PARI/GP [`alginvol`](#val-alginvol).

### <a name="val-algisassociative"></a>`algisassociative`

```sml
val algisassociative : PariGen.ctx -> args -> PariGen.gen
```

`algisassociative ctx args` invokes PARI/GP [`algisassociative`](#val-algisassociative) via `lib/math/csa` `AssocAlg (algisassociative)`.

**Equivalents** PARI/GP [`algisassociative`](#val-algisassociative).

### <a name="val-algiscommutative"></a>`algiscommutative`

```sml
val algiscommutative : PariGen.ctx -> args -> PariGen.gen
```

`algiscommutative ctx args` invokes PARI/GP [`algiscommutative`](#val-algiscommutative) via `lib/math/csa` `AssocAlg (algiscommutative)`.

**Equivalents** PARI/GP [`algiscommutative`](#val-algiscommutative).

### <a name="val-algisdivision"></a>`algisdivision`

```sml
val algisdivision : PariGen.ctx -> args -> PariGen.gen
```

`algisdivision ctx args` invokes PARI/GP [`algisdivision`](#val-algisdivision) via `lib/math/csa` `AssocAlg (algisdivision)`.

**Equivalents** PARI/GP [`algisdivision`](#val-algisdivision).

### <a name="val-algisdivl"></a>`algisdivl`

```sml
val algisdivl : PariGen.ctx -> args -> PariGen.gen
```

`algisdivl ctx args` invokes PARI/GP [`algisdivl`](#val-algisdivl) via `lib/math/csa` `AssocAlg (algisdivl)`.

**Equivalents** PARI/GP [`algisdivl`](#val-algisdivl).

### <a name="val-algisinv"></a>`algisinv`

```sml
val algisinv : PariGen.ctx -> args -> PariGen.gen
```

`algisinv ctx args` invokes PARI/GP [`algisinv`](#val-algisinv) via `lib/math/csa` `AssocAlg (algisinv)`.

**Equivalents** PARI/GP [`algisinv`](#val-algisinv).

### <a name="val-algisisom"></a>`algisisom`

```sml
val algisisom : PariGen.ctx -> args -> PariGen.gen
```

`algisisom ctx args` invokes PARI/GP [`algisisom`](#val-algisisom) via `lib/math/csa` `AssocAlg (algisisom)`.

**Equivalents** PARI/GP [`algisisom`](#val-algisisom).

### <a name="val-algisquatalg"></a>`algisquatalg`

```sml
val algisquatalg : PariGen.ctx -> args -> PariGen.gen
```

`algisquatalg ctx args` invokes PARI/GP [`algisquatalg`](#val-algisquatalg) via `lib/math/csa` `CsAlg (algisquatalg)`.

**Equivalents** PARI/GP [`algisquatalg`](#val-algisquatalg).

### <a name="val-algisramified"></a>`algisramified`

```sml
val algisramified : PariGen.ctx -> args -> PariGen.gen
```

`algisramified ctx args` invokes PARI/GP [`algisramified`](#val-algisramified) via `lib/math/csa` `CsAlg (algisramified)`.

**Equivalents** PARI/GP [`algisramified`](#val-algisramified).

### <a name="val-algissemisimple"></a>`algissemisimple`

```sml
val algissemisimple : PariGen.ctx -> args -> PariGen.gen
```

`algissemisimple ctx args` invokes PARI/GP [`algissemisimple`](#val-algissemisimple) via `lib/math/csa` `AssocAlg (algissemisimple)`.

**Equivalents** PARI/GP [`algissemisimple`](#val-algissemisimple).

### <a name="val-algissimple"></a>`algissimple`

```sml
val algissimple : PariGen.ctx -> args -> PariGen.gen
```

`algissimple ctx args` invokes PARI/GP [`algissimple`](#val-algissimple) via `lib/math/csa` `AssocAlg (algissimple)`.

**Equivalents** PARI/GP [`algissimple`](#val-algissimple).

### <a name="val-algissplit"></a>`algissplit`

```sml
val algissplit : PariGen.ctx -> args -> PariGen.gen
```

`algissplit ctx args` invokes PARI/GP [`algissplit`](#val-algissplit) via `lib/math/csa` `CsAlg (algissplit)`.

**Equivalents** PARI/GP [`algissplit`](#val-algissplit).

### <a name="val-alglatadd"></a>`alglatadd`

```sml
val alglatadd : PariGen.ctx -> args -> PariGen.gen
```

`alglatadd ctx args` invokes PARI/GP [`alglatadd`](#val-alglatadd) via `lib/math/csa` `CsAlg (alglatadd)`.

**Equivalents** PARI/GP [`alglatadd`](#val-alglatadd).

### <a name="val-alglatcontains"></a>`alglatcontains`

```sml
val alglatcontains : PariGen.ctx -> args -> PariGen.gen
```

`alglatcontains ctx args` invokes PARI/GP [`alglatcontains`](#val-alglatcontains) via `lib/math/csa` `CsAlg (alglatcontains)`.

**Equivalents** PARI/GP [`alglatcontains`](#val-alglatcontains).

### <a name="val-alglatelement"></a>`alglatelement`

```sml
val alglatelement : PariGen.ctx -> args -> PariGen.gen
```

`alglatelement ctx args` invokes PARI/GP [`alglatelement`](#val-alglatelement) via `lib/math/csa` `CsAlg (alglatelement)`.

**Equivalents** PARI/GP [`alglatelement`](#val-alglatelement).

### <a name="val-alglathnf"></a>`alglathnf`

```sml
val alglathnf : PariGen.ctx -> args -> PariGen.gen
```

`alglathnf ctx args` invokes PARI/GP [`alglathnf`](#val-alglathnf) via `lib/math/csa` `CsAlg (alglathnf)`.

**Equivalents** PARI/GP [`alglathnf`](#val-alglathnf).

### <a name="val-alglatindex"></a>`alglatindex`

```sml
val alglatindex : PariGen.ctx -> args -> PariGen.gen
```

`alglatindex ctx args` invokes PARI/GP [`alglatindex`](#val-alglatindex) via `lib/math/csa` `CsAlg (alglatindex)`.

**Equivalents** PARI/GP [`alglatindex`](#val-alglatindex).

### <a name="val-alglatinter"></a>`alglatinter`

```sml
val alglatinter : PariGen.ctx -> args -> PariGen.gen
```

`alglatinter ctx args` invokes PARI/GP [`alglatinter`](#val-alglatinter) via `lib/math/csa` `CsAlg (alglatinter)`.

**Equivalents** PARI/GP [`alglatinter`](#val-alglatinter).

### <a name="val-alglatlefttransporter"></a>`alglatlefttransporter`

```sml
val alglatlefttransporter : PariGen.ctx -> args -> PariGen.gen
```

`alglatlefttransporter ctx args` invokes PARI/GP [`alglatlefttransporter`](#val-alglatlefttransporter) via `lib/math/csa` `CsAlg (alglatlefttransporter)`.

**Equivalents** PARI/GP [`alglatlefttransporter`](#val-alglatlefttransporter).

### <a name="val-alglatmul"></a>`alglatmul`

```sml
val alglatmul : PariGen.ctx -> args -> PariGen.gen
```

`alglatmul ctx args` invokes PARI/GP [`alglatmul`](#val-alglatmul) via `lib/math/csa` `CsAlg (alglatmul)`.

**Equivalents** PARI/GP [`alglatmul`](#val-alglatmul).

### <a name="val-alglatrighttransporter"></a>`alglatrighttransporter`

```sml
val alglatrighttransporter : PariGen.ctx -> args -> PariGen.gen
```

`alglatrighttransporter ctx args` invokes PARI/GP [`alglatrighttransporter`](#val-alglatrighttransporter) via `lib/math/csa` `CsAlg (alglatrighttransporter)`.

**Equivalents** PARI/GP [`alglatrighttransporter`](#val-alglatrighttransporter).

### <a name="val-alglatsubset"></a>`alglatsubset`

```sml
val alglatsubset : PariGen.ctx -> args -> PariGen.gen
```

`alglatsubset ctx args` invokes PARI/GP [`alglatsubset`](#val-alglatsubset) via `lib/math/csa` `CsAlg (alglatsubset)`.

**Equivalents** PARI/GP [`alglatsubset`](#val-alglatsubset).

### <a name="val-algmakeintegral"></a>`algmakeintegral`

```sml
val algmakeintegral : PariGen.ctx -> args -> PariGen.gen
```

`algmakeintegral ctx args` invokes PARI/GP [`algmakeintegral`](#val-algmakeintegral) via `lib/math/csa` `CsAlg (algmakeintegral)`.

**Equivalents** PARI/GP [`algmakeintegral`](#val-algmakeintegral).

### <a name="val-algmodpr"></a>`algmodpr`

```sml
val algmodpr : PariGen.ctx -> args -> PariGen.gen
```

`algmodpr ctx args` invokes PARI/GP [`algmodpr`](#val-algmodpr) via `lib/math/csa` `CsAlg (algmodpr)`.

**Equivalents** PARI/GP [`algmodpr`](#val-algmodpr).

### <a name="val-algmodprinit"></a>`algmodprinit`

```sml
val algmodprinit : PariGen.ctx -> args -> PariGen.gen
```

`algmodprinit ctx args` invokes PARI/GP [`algmodprinit`](#val-algmodprinit) via `lib/math/csa` `CsAlg (algmodprinit)`.

**Equivalents** PARI/GP [`algmodprinit`](#val-algmodprinit).

### <a name="val-algmodprlift"></a>`algmodprlift`

```sml
val algmodprlift : PariGen.ctx -> args -> PariGen.gen
```

`algmodprlift ctx args` invokes PARI/GP [`algmodprlift`](#val-algmodprlift) via `lib/math/csa` `CsAlg (algmodprlift)`.

**Equivalents** PARI/GP [`algmodprlift`](#val-algmodprlift).

### <a name="val-algmul"></a>`algmul`

```sml
val algmul : PariGen.ctx -> args -> PariGen.gen
```

`algmul ctx args` invokes PARI/GP [`algmul`](#val-algmul) via `lib/math/csa` `AssocAlg (algmul)`.

**Equivalents** PARI/GP [`algmul`](#val-algmul).

### <a name="val-algmultable"></a>`algmultable`

```sml
val algmultable : PariGen.ctx -> args -> PariGen.gen
```

`algmultable ctx args` invokes PARI/GP [`algmultable`](#val-algmultable) via `lib/math/csa` `AssocAlg (algmultable)`.

**Equivalents** PARI/GP [`algmultable`](#val-algmultable).

### <a name="val-algneg"></a>`algneg`

```sml
val algneg : PariGen.ctx -> args -> PariGen.gen
```

`algneg ctx args` invokes PARI/GP [`algneg`](#val-algneg) via `lib/math/csa` `AssocAlg (algneg)`.

**Equivalents** PARI/GP [`algneg`](#val-algneg).

### <a name="val-algnewprec"></a>`algnewprec`

```sml
val algnewprec : PariGen.ctx -> args -> PariGen.gen
```

`algnewprec ctx args` invokes PARI/GP [`algnewprec`](#val-algnewprec) via `lib/math/csa` `CsAlg (algnewprec)`.

**Equivalents** PARI/GP [`algnewprec`](#val-algnewprec).

### <a name="val-algnorm"></a>`algnorm`

```sml
val algnorm : PariGen.ctx -> args -> PariGen.gen
```

`algnorm ctx args` invokes PARI/GP [`algnorm`](#val-algnorm) via `lib/math/csa` `AssocAlg (algnorm)`.

**Equivalents** PARI/GP [`algnorm`](#val-algnorm).

### <a name="val-algpoleval"></a>`algpoleval`

```sml
val algpoleval : PariGen.ctx -> args -> PariGen.gen
```

`algpoleval ctx args` invokes PARI/GP [`algpoleval`](#val-algpoleval) via `lib/math/csa` `AssocAlg (algpoleval)`.

**Equivalents** PARI/GP [`algpoleval`](#val-algpoleval).

### <a name="val-algpow"></a>`algpow`

```sml
val algpow : PariGen.ctx -> args -> PariGen.gen
```

`algpow ctx args` invokes PARI/GP [`algpow`](#val-algpow) via `lib/math/csa` `AssocAlg (algpow)`.

**Equivalents** PARI/GP [`algpow`](#val-algpow).

### <a name="val-algprimesubalg"></a>`algprimesubalg`

```sml
val algprimesubalg : PariGen.ctx -> args -> PariGen.gen
```

`algprimesubalg ctx args` invokes PARI/GP [`algprimesubalg`](#val-algprimesubalg) via `lib/math/csa` `AssocAlg (algprimesubalg)`.

**Equivalents** PARI/GP [`algprimesubalg`](#val-algprimesubalg).

### <a name="val-algquattobasis"></a>`algquattobasis`

```sml
val algquattobasis : PariGen.ctx -> args -> PariGen.gen
```

`algquattobasis ctx args` invokes PARI/GP [`algquattobasis`](#val-algquattobasis) via `lib/math/csa` `CsAlg (algquattobasis)`.

**Equivalents** PARI/GP [`algquattobasis`](#val-algquattobasis).

### <a name="val-algquotient"></a>`algquotient`

```sml
val algquotient : PariGen.ctx -> args -> PariGen.gen
```

`algquotient ctx args` invokes PARI/GP [`algquotient`](#val-algquotient) via `lib/math/csa` `AssocAlg (algquotient)`.

**Equivalents** PARI/GP [`algquotient`](#val-algquotient).

### <a name="val-algradical"></a>`algradical`

```sml
val algradical : PariGen.ctx -> args -> PariGen.gen
```

`algradical ctx args` invokes PARI/GP [`algradical`](#val-algradical) via `lib/math/csa` `AssocAlg (algradical)`.

**Equivalents** PARI/GP [`algradical`](#val-algradical).

### <a name="val-algramifiedplaces"></a>`algramifiedplaces`

```sml
val algramifiedplaces : PariGen.ctx -> args -> PariGen.gen
```

`algramifiedplaces ctx args` invokes PARI/GP [`algramifiedplaces`](#val-algramifiedplaces) via `lib/math/csa` `CsAlg (algramifiedplaces)`.

**Equivalents** PARI/GP [`algramifiedplaces`](#val-algramifiedplaces).

### <a name="val-algrandom"></a>`algrandom`

```sml
val algrandom : PariGen.ctx -> args -> PariGen.gen
```

`algrandom ctx args` invokes PARI/GP [`algrandom`](#val-algrandom) via `lib/math/csa` `AssocAlg (algrandom)`.

**Equivalents** PARI/GP [`algrandom`](#val-algrandom).

### <a name="val-algrelmultable"></a>`algrelmultable`

```sml
val algrelmultable : PariGen.ctx -> args -> PariGen.gen
```

`algrelmultable ctx args` invokes PARI/GP [`algrelmultable`](#val-algrelmultable) via `lib/math/csa` `CsAlg (algrelmultable)`.

**Equivalents** PARI/GP [`algrelmultable`](#val-algrelmultable).

### <a name="val-algsimpledec"></a>`algsimpledec`

```sml
val algsimpledec : PariGen.ctx -> args -> PariGen.gen
```

`algsimpledec ctx args` invokes PARI/GP [`algsimpledec`](#val-algsimpledec) via `lib/math/csa` `AssocAlg (algsimpledec)`.

**Equivalents** PARI/GP [`algsimpledec`](#val-algsimpledec).

### <a name="val-algskolemnoether"></a>`algskolemnoether`

```sml
val algskolemnoether : PariGen.ctx -> args -> PariGen.gen
```

`algskolemnoether ctx args` invokes PARI/GP [`algskolemnoether`](#val-algskolemnoether) via `lib/math/csa` `CsAlg (algskolemnoether)`.

**Equivalents** PARI/GP [`algskolemnoether`](#val-algskolemnoether).

### <a name="val-algsplit"></a>`algsplit`

```sml
val algsplit : PariGen.ctx -> args -> PariGen.gen
```

`algsplit ctx args` invokes PARI/GP [`algsplit`](#val-algsplit) via `lib/math/csa` `CsAlg (algsplit)`.

**Equivalents** PARI/GP [`algsplit`](#val-algsplit).

### <a name="val-algsplittingdata"></a>`algsplittingdata`

```sml
val algsplittingdata : PariGen.ctx -> args -> PariGen.gen
```

`algsplittingdata ctx args` invokes PARI/GP [`algsplittingdata`](#val-algsplittingdata) via `lib/math/csa` `CsAlg (algsplittingdata)`.

**Equivalents** PARI/GP [`algsplittingdata`](#val-algsplittingdata).

### <a name="val-algsplittingfield"></a>`algsplittingfield`

```sml
val algsplittingfield : PariGen.ctx -> args -> PariGen.gen
```

`algsplittingfield ctx args` invokes PARI/GP [`algsplittingfield`](#val-algsplittingfield) via `lib/math/csa` `CsAlg (algsplittingfield)`.

**Equivalents** PARI/GP [`algsplittingfield`](#val-algsplittingfield).

### <a name="val-algsqr"></a>`algsqr`

```sml
val algsqr : PariGen.ctx -> args -> PariGen.gen
```

`algsqr ctx args` invokes PARI/GP [`algsqr`](#val-algsqr) via `lib/math/csa` `AssocAlg (algsqr)`.

**Equivalents** PARI/GP [`algsqr`](#val-algsqr).

### <a name="val-algsub"></a>`algsub`

```sml
val algsub : PariGen.ctx -> args -> PariGen.gen
```

`algsub ctx args` invokes PARI/GP [`algsub`](#val-algsub) via `lib/math/csa` `AssocAlg (algsub)`.

**Equivalents** PARI/GP [`algsub`](#val-algsub).

### <a name="val-algsubalg"></a>`algsubalg`

```sml
val algsubalg : PariGen.ctx -> args -> PariGen.gen
```

`algsubalg ctx args` invokes PARI/GP [`algsubalg`](#val-algsubalg) via `lib/math/csa` `AssocAlg (algsubalg)`.

**Equivalents** PARI/GP [`algsubalg`](#val-algsubalg).

### <a name="val-algtableinit"></a>`algtableinit`

```sml
val algtableinit : PariGen.ctx -> args -> PariGen.gen
```

`algtableinit ctx args` invokes PARI/GP [`algtableinit`](#val-algtableinit) via `lib/math/csa` `AssocAlg (algtableinit)`.

**Equivalents** PARI/GP [`algtableinit`](#val-algtableinit).

### <a name="val-algtensor"></a>`algtensor`

```sml
val algtensor : PariGen.ctx -> args -> PariGen.gen
```

`algtensor ctx args` invokes PARI/GP [`algtensor`](#val-algtensor) via `lib/math/csa` `AssocAlg (algtensor)`.

**Equivalents** PARI/GP [`algtensor`](#val-algtensor).

### <a name="val-algtomatrix"></a>`algtomatrix`

```sml
val algtomatrix : PariGen.ctx -> args -> PariGen.gen
```

`algtomatrix ctx args` invokes PARI/GP [`algtomatrix`](#val-algtomatrix) via `lib/math/csa` `AssocAlg (algtomatrix)`.

**Equivalents** PARI/GP [`algtomatrix`](#val-algtomatrix).

### <a name="val-algtrace"></a>`algtrace`

```sml
val algtrace : PariGen.ctx -> args -> PariGen.gen
```

`algtrace ctx args` invokes PARI/GP [`algtrace`](#val-algtrace) via `lib/math/csa` `AssocAlg (algtrace)`.

**Equivalents** PARI/GP [`algtrace`](#val-algtrace).

### <a name="val-algtype"></a>`algtype`

```sml
val algtype : PariGen.ctx -> args -> PariGen.gen
```

`algtype ctx args` invokes PARI/GP [`algtype`](#val-algtype) via `lib/math/csa` `AssocAlg (algtype)`.

**Equivalents** PARI/GP [`algtype`](#val-algtype).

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

---

<sub>Generated by runedoc from lib/compat/pari/pari\_sig.sml; do not edit.</sub>
