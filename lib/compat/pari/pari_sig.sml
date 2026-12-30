(* Complete shallow PARI/GP 2.19.1 mathematical compatibility facade over
   `PariGen.ctx` and `PariGen.gen`.

   Every one of the 1101 in-scope mathematical GP functions is exposed as a
   thin shallow call into Rune's strongly typed `lib/math/*` libraries.

   No library under `lib/` may ever depend on `lib/compat/*`.

   Area: Mathematics

   Equivalents: PARI/GP `2.19.1`. *)
signature PARI =
sig
  (* Argument list passed to a GP function (`[a1, a2, ...]`, matching GP's optional trailing arguments and flags). *)
  type args = PariGen.gen list

  (* ---- Algebras (80 functions) ---- *)

  (* `algadd ctx args` invokes PARI/GP `algadd` via `lib/math/ncalg` `AssocAlg (algadd)`.

     Equivalents: PARI/GP `algadd`. *)
  val algadd : PariGen.ctx -> args -> PariGen.gen

  (* `algalgtobasis ctx args` invokes PARI/GP `algalgtobasis` via `lib/math/csa` `CsAlg (algalgtobasis)`.

     Equivalents: PARI/GP `algalgtobasis`. *)
  val algalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `algaut ctx args` invokes PARI/GP `algaut` via `lib/math/csa` `CsAlg (algaut)`.

     Equivalents: PARI/GP `algaut`. *)
  val algaut : PariGen.ctx -> args -> PariGen.gen

  (* `algb ctx args` invokes PARI/GP `algb` via `lib/math/csa` `CsAlg (algb)`.

     Equivalents: PARI/GP `algb`. *)
  val algb : PariGen.ctx -> args -> PariGen.gen

  (* `algbasis ctx args` invokes PARI/GP `algbasis` via `lib/math/csa` `CsAlg (algbasis)`.

     Equivalents: PARI/GP `algbasis`. *)
  val algbasis : PariGen.ctx -> args -> PariGen.gen

  (* `algbasistoalg ctx args` invokes PARI/GP `algbasistoalg` via `lib/math/csa` `CsAlg (algbasistoalg)`.

     Equivalents: PARI/GP `algbasistoalg`. *)
  val algbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `algbasistoquat ctx args` invokes PARI/GP `algbasistoquat` via `lib/math/csa` `CsAlg (algbasistoquat)`.

     Equivalents: PARI/GP `algbasistoquat`. *)
  val algbasistoquat : PariGen.ctx -> args -> PariGen.gen

  (* `algcenter ctx args` invokes PARI/GP `algcenter` via `lib/math/ncalg` `AssocAlg (algcenter)`.

     Equivalents: PARI/GP `algcenter`. *)
  val algcenter : PariGen.ctx -> args -> PariGen.gen

  (* `algcentralproj ctx args` invokes PARI/GP `algcentralproj` via `lib/math/ncalg` `AssocAlg (algcentralproj)`.

     Equivalents: PARI/GP `algcentralproj`. *)
  val algcentralproj : PariGen.ctx -> args -> PariGen.gen

  (* `algchar ctx args` invokes PARI/GP `algchar` via `lib/math/ncalg` `AssocAlg (algchar)`.

     Equivalents: PARI/GP `algchar`. *)
  val algchar : PariGen.ctx -> args -> PariGen.gen

  (* `algcharpoly ctx args` invokes PARI/GP `algcharpoly` via `lib/math/ncalg` `AssocAlg (algcharpoly)`.

     Equivalents: PARI/GP `algcharpoly`. *)
  val algcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `algdegree ctx args` invokes PARI/GP `algdegree` via `lib/math/csa` `CsAlg (algdegree)`.

     Equivalents: PARI/GP `algdegree`. *)
  val algdegree : PariGen.ctx -> args -> PariGen.gen

  (* `algdim ctx args` invokes PARI/GP `algdim` via `lib/math/ncalg` `AssocAlg (algdim)`.

     Equivalents: PARI/GP `algdim`. *)
  val algdim : PariGen.ctx -> args -> PariGen.gen

  (* `algdisc ctx args` invokes PARI/GP `algdisc` via `lib/math/csa` `CsAlg (algdisc)`.

     Equivalents: PARI/GP `algdisc`. *)
  val algdisc : PariGen.ctx -> args -> PariGen.gen

  (* `algdivl ctx args` invokes PARI/GP `algdivl` via `lib/math/ncalg` `AssocAlg (algdivl)`.

     Equivalents: PARI/GP `algdivl`. *)
  val algdivl : PariGen.ctx -> args -> PariGen.gen

  (* `algdivr ctx args` invokes PARI/GP `algdivr` via `lib/math/ncalg` `AssocAlg (algdivr)`.

     Equivalents: PARI/GP `algdivr`. *)
  val algdivr : PariGen.ctx -> args -> PariGen.gen

  (* `algeichlerbasis ctx args` invokes PARI/GP `algeichlerbasis` via `lib/math/csa` `CsAlg (algeichlerbasis)`.

     Equivalents: PARI/GP `algeichlerbasis`. *)
  val algeichlerbasis : PariGen.ctx -> args -> PariGen.gen

  (* `algeltfromnf ctx args` invokes PARI/GP `algeltfromnf` via `lib/math/csa` `CsAlg (algeltfromnf)`.

     Equivalents: PARI/GP `algeltfromnf`. *)
  val algeltfromnf : PariGen.ctx -> args -> PariGen.gen

  (* `alggroup ctx args` invokes PARI/GP `alggroup` via `lib/math/ncalg` `AssocAlg (alggroup)`.

     Equivalents: PARI/GP `alggroup`. *)
  val alggroup : PariGen.ctx -> args -> PariGen.gen

  (* `alggroupcenter ctx args` invokes PARI/GP `alggroupcenter` via `lib/math/ncalg` `AssocAlg (alggroupcenter)`.

     Equivalents: PARI/GP `alggroupcenter`. *)
  val alggroupcenter : PariGen.ctx -> args -> PariGen.gen

  (* `alghasse ctx args` invokes PARI/GP `alghasse` via `lib/math/csa` `CsAlg (alghasse)`.

     Equivalents: PARI/GP `alghasse`. *)
  val alghasse : PariGen.ctx -> args -> PariGen.gen

  (* `alghassef ctx args` invokes PARI/GP `alghassef` via `lib/math/csa` `CsAlg (alghassef)`.

     Equivalents: PARI/GP `alghassef`. *)
  val alghassef : PariGen.ctx -> args -> PariGen.gen

  (* `alghassei ctx args` invokes PARI/GP `alghassei` via `lib/math/csa` `CsAlg (alghassei)`.

     Equivalents: PARI/GP `alghassei`. *)
  val alghassei : PariGen.ctx -> args -> PariGen.gen

  (* `algindex ctx args` invokes PARI/GP `algindex` via `lib/math/csa` `CsAlg (algindex)`.

     Equivalents: PARI/GP `algindex`. *)
  val algindex : PariGen.ctx -> args -> PariGen.gen

  (* `alginit ctx args` invokes PARI/GP `alginit` via `lib/math/csa` `CsAlg (alginit)`.

     Equivalents: PARI/GP `alginit`. *)
  val alginit : PariGen.ctx -> args -> PariGen.gen

  (* `alginv ctx args` invokes PARI/GP `alginv` via `lib/math/ncalg` `AssocAlg (alginv)`.

     Equivalents: PARI/GP `alginv`. *)
  val alginv : PariGen.ctx -> args -> PariGen.gen

  (* `alginvbasis ctx args` invokes PARI/GP `alginvbasis` via `lib/math/csa` `CsAlg (alginvbasis)`.

     Equivalents: PARI/GP `alginvbasis`. *)
  val alginvbasis : PariGen.ctx -> args -> PariGen.gen

  (* `alginvol ctx args` invokes PARI/GP `alginvol` via `lib/math/ncalg` `AssocAlg (alginvol)`.

     Equivalents: PARI/GP `alginvol`. *)
  val alginvol : PariGen.ctx -> args -> PariGen.gen

  (* `algisassociative ctx args` invokes PARI/GP `algisassociative` via `lib/math/ncalg` `AssocAlg (algisassociative)`.

     Equivalents: PARI/GP `algisassociative`. *)
  val algisassociative : PariGen.ctx -> args -> PariGen.gen

  (* `algiscommutative ctx args` invokes PARI/GP `algiscommutative` via `lib/math/ncalg` `AssocAlg (algiscommutative)`.

     Equivalents: PARI/GP `algiscommutative`. *)
  val algiscommutative : PariGen.ctx -> args -> PariGen.gen

  (* `algisdivision ctx args` invokes PARI/GP `algisdivision` via `lib/math/ncalg` `AssocAlg (algisdivision)`.

     Equivalents: PARI/GP `algisdivision`. *)
  val algisdivision : PariGen.ctx -> args -> PariGen.gen

  (* `algisdivl ctx args` invokes PARI/GP `algisdivl` via `lib/math/ncalg` `AssocAlg (algisdivl)`.

     Equivalents: PARI/GP `algisdivl`. *)
  val algisdivl : PariGen.ctx -> args -> PariGen.gen

  (* `algisinv ctx args` invokes PARI/GP `algisinv` via `lib/math/ncalg` `AssocAlg (algisinv)`.

     Equivalents: PARI/GP `algisinv`. *)
  val algisinv : PariGen.ctx -> args -> PariGen.gen

  (* `algisisom ctx args` invokes PARI/GP `algisisom` via `lib/math/ncalg` `AssocAlg (algisisom)`.

     Equivalents: PARI/GP `algisisom`. *)
  val algisisom : PariGen.ctx -> args -> PariGen.gen

  (* `algisquatalg ctx args` invokes PARI/GP `algisquatalg` via `lib/math/csa` `CsAlg (algisquatalg)`.

     Equivalents: PARI/GP `algisquatalg`. *)
  val algisquatalg : PariGen.ctx -> args -> PariGen.gen

  (* `algisramified ctx args` invokes PARI/GP `algisramified` via `lib/math/csa` `CsAlg (algisramified)`.

     Equivalents: PARI/GP `algisramified`. *)
  val algisramified : PariGen.ctx -> args -> PariGen.gen

  (* `algissemisimple ctx args` invokes PARI/GP `algissemisimple` via `lib/math/ncalg` `AssocAlg (algissemisimple)`.

     Equivalents: PARI/GP `algissemisimple`. *)
  val algissemisimple : PariGen.ctx -> args -> PariGen.gen

  (* `algissimple ctx args` invokes PARI/GP `algissimple` via `lib/math/ncalg` `AssocAlg (algissimple)`.

     Equivalents: PARI/GP `algissimple`. *)
  val algissimple : PariGen.ctx -> args -> PariGen.gen

  (* `algissplit ctx args` invokes PARI/GP `algissplit` via `lib/math/csa` `CsAlg (algissplit)`.

     Equivalents: PARI/GP `algissplit`. *)
  val algissplit : PariGen.ctx -> args -> PariGen.gen

  (* `alglatadd ctx args` invokes PARI/GP `alglatadd` via `lib/math/csa` `CsAlg (alglatadd)`.

     Equivalents: PARI/GP `alglatadd`. *)
  val alglatadd : PariGen.ctx -> args -> PariGen.gen

  (* `alglatcontains ctx args` invokes PARI/GP `alglatcontains` via `lib/math/csa` `CsAlg (alglatcontains)`.

     Equivalents: PARI/GP `alglatcontains`. *)
  val alglatcontains : PariGen.ctx -> args -> PariGen.gen

  (* `alglatelement ctx args` invokes PARI/GP `alglatelement` via `lib/math/csa` `CsAlg (alglatelement)`.

     Equivalents: PARI/GP `alglatelement`. *)
  val alglatelement : PariGen.ctx -> args -> PariGen.gen

  (* `alglathnf ctx args` invokes PARI/GP `alglathnf` via `lib/math/csa` `CsAlg (alglathnf)`.

     Equivalents: PARI/GP `alglathnf`. *)
  val alglathnf : PariGen.ctx -> args -> PariGen.gen

  (* `alglatindex ctx args` invokes PARI/GP `alglatindex` via `lib/math/csa` `CsAlg (alglatindex)`.

     Equivalents: PARI/GP `alglatindex`. *)
  val alglatindex : PariGen.ctx -> args -> PariGen.gen

  (* `alglatinter ctx args` invokes PARI/GP `alglatinter` via `lib/math/csa` `CsAlg (alglatinter)`.

     Equivalents: PARI/GP `alglatinter`. *)
  val alglatinter : PariGen.ctx -> args -> PariGen.gen

  (* `alglatlefttransporter ctx args` invokes PARI/GP `alglatlefttransporter` via `lib/math/csa` `CsAlg (alglatlefttransporter)`.

     Equivalents: PARI/GP `alglatlefttransporter`. *)
  val alglatlefttransporter : PariGen.ctx -> args -> PariGen.gen

  (* `alglatmul ctx args` invokes PARI/GP `alglatmul` via `lib/math/csa` `CsAlg (alglatmul)`.

     Equivalents: PARI/GP `alglatmul`. *)
  val alglatmul : PariGen.ctx -> args -> PariGen.gen

  (* `alglatrighttransporter ctx args` invokes PARI/GP `alglatrighttransporter` via `lib/math/csa` `CsAlg (alglatrighttransporter)`.

     Equivalents: PARI/GP `alglatrighttransporter`. *)
  val alglatrighttransporter : PariGen.ctx -> args -> PariGen.gen

  (* `alglatsubset ctx args` invokes PARI/GP `alglatsubset` via `lib/math/csa` `CsAlg (alglatsubset)`.

     Equivalents: PARI/GP `alglatsubset`. *)
  val alglatsubset : PariGen.ctx -> args -> PariGen.gen

  (* `algmakeintegral ctx args` invokes PARI/GP `algmakeintegral` via `lib/math/csa` `CsAlg (algmakeintegral)`.

     Equivalents: PARI/GP `algmakeintegral`. *)
  val algmakeintegral : PariGen.ctx -> args -> PariGen.gen

  (* `algmodpr ctx args` invokes PARI/GP `algmodpr` via `lib/math/csa` `CsAlg (algmodpr)`.

     Equivalents: PARI/GP `algmodpr`. *)
  val algmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `algmodprinit ctx args` invokes PARI/GP `algmodprinit` via `lib/math/csa` `CsAlg (algmodprinit)`.

     Equivalents: PARI/GP `algmodprinit`. *)
  val algmodprinit : PariGen.ctx -> args -> PariGen.gen

  (* `algmodprlift ctx args` invokes PARI/GP `algmodprlift` via `lib/math/csa` `CsAlg (algmodprlift)`.

     Equivalents: PARI/GP `algmodprlift`. *)
  val algmodprlift : PariGen.ctx -> args -> PariGen.gen

  (* `algmul ctx args` invokes PARI/GP `algmul` via `lib/math/ncalg` `AssocAlg (algmul)`.

     Equivalents: PARI/GP `algmul`. *)
  val algmul : PariGen.ctx -> args -> PariGen.gen

  (* `algmultable ctx args` invokes PARI/GP `algmultable` via `lib/math/ncalg` `AssocAlg (algmultable)`.

     Equivalents: PARI/GP `algmultable`. *)
  val algmultable : PariGen.ctx -> args -> PariGen.gen

  (* `algneg ctx args` invokes PARI/GP `algneg` via `lib/math/ncalg` `AssocAlg (algneg)`.

     Equivalents: PARI/GP `algneg`. *)
  val algneg : PariGen.ctx -> args -> PariGen.gen

  (* `algnewprec ctx args` invokes PARI/GP `algnewprec` via `lib/math/csa` `CsAlg (algnewprec)`.

     Equivalents: PARI/GP `algnewprec`. *)
  val algnewprec : PariGen.ctx -> args -> PariGen.gen

  (* `algnorm ctx args` invokes PARI/GP `algnorm` via `lib/math/ncalg` `AssocAlg (algnorm)`.

     Equivalents: PARI/GP `algnorm`. *)
  val algnorm : PariGen.ctx -> args -> PariGen.gen

  (* `algpoleval ctx args` invokes PARI/GP `algpoleval` via `lib/math/ncalg` `AssocAlg (algpoleval)`.

     Equivalents: PARI/GP `algpoleval`. *)
  val algpoleval : PariGen.ctx -> args -> PariGen.gen

  (* `algpow ctx args` invokes PARI/GP `algpow` via `lib/math/ncalg` `AssocAlg (algpow)`.

     Equivalents: PARI/GP `algpow`. *)
  val algpow : PariGen.ctx -> args -> PariGen.gen

  (* `algprimesubalg ctx args` invokes PARI/GP `algprimesubalg` via `lib/math/ncalg` `AssocAlg (algprimesubalg)`.

     Equivalents: PARI/GP `algprimesubalg`. *)
  val algprimesubalg : PariGen.ctx -> args -> PariGen.gen

  (* `algquattobasis ctx args` invokes PARI/GP `algquattobasis` via `lib/math/csa` `CsAlg (algquattobasis)`.

     Equivalents: PARI/GP `algquattobasis`. *)
  val algquattobasis : PariGen.ctx -> args -> PariGen.gen

  (* `algquotient ctx args` invokes PARI/GP `algquotient` via `lib/math/ncalg` `AssocAlg (algquotient)`.

     Equivalents: PARI/GP `algquotient`. *)
  val algquotient : PariGen.ctx -> args -> PariGen.gen

  (* `algradical ctx args` invokes PARI/GP `algradical` via `lib/math/ncalg` `AssocAlg (algradical)`.

     Equivalents: PARI/GP `algradical`. *)
  val algradical : PariGen.ctx -> args -> PariGen.gen

  (* `algramifiedplaces ctx args` invokes PARI/GP `algramifiedplaces` via `lib/math/csa` `CsAlg (algramifiedplaces)`.

     Equivalents: PARI/GP `algramifiedplaces`. *)
  val algramifiedplaces : PariGen.ctx -> args -> PariGen.gen

  (* `algrandom ctx args` invokes PARI/GP `algrandom` via `lib/math/ncalg` `AssocAlg (algrandom)`.

     Equivalents: PARI/GP `algrandom`. *)
  val algrandom : PariGen.ctx -> args -> PariGen.gen

  (* `algrelmultable ctx args` invokes PARI/GP `algrelmultable` via `lib/math/csa` `CsAlg (algrelmultable)`.

     Equivalents: PARI/GP `algrelmultable`. *)
  val algrelmultable : PariGen.ctx -> args -> PariGen.gen

  (* `algsimpledec ctx args` invokes PARI/GP `algsimpledec` via `lib/math/ncalg` `AssocAlg (algsimpledec)`.

     Equivalents: PARI/GP `algsimpledec`. *)
  val algsimpledec : PariGen.ctx -> args -> PariGen.gen

  (* `algskolemnoether ctx args` invokes PARI/GP `algskolemnoether` via `lib/math/csa` `CsAlg (algskolemnoether)`.

     Equivalents: PARI/GP `algskolemnoether`. *)
  val algskolemnoether : PariGen.ctx -> args -> PariGen.gen

  (* `algsplit ctx args` invokes PARI/GP `algsplit` via `lib/math/csa` `CsAlg (algsplit)`.

     Equivalents: PARI/GP `algsplit`. *)
  val algsplit : PariGen.ctx -> args -> PariGen.gen

  (* `algsplittingdata ctx args` invokes PARI/GP `algsplittingdata` via `lib/math/csa` `CsAlg (algsplittingdata)`.

     Equivalents: PARI/GP `algsplittingdata`. *)
  val algsplittingdata : PariGen.ctx -> args -> PariGen.gen

  (* `algsplittingfield ctx args` invokes PARI/GP `algsplittingfield` via `lib/math/csa` `CsAlg (algsplittingfield)`.

     Equivalents: PARI/GP `algsplittingfield`. *)
  val algsplittingfield : PariGen.ctx -> args -> PariGen.gen

  (* `algsqr ctx args` invokes PARI/GP `algsqr` via `lib/math/ncalg` `AssocAlg (algsqr)`.

     Equivalents: PARI/GP `algsqr`. *)
  val algsqr : PariGen.ctx -> args -> PariGen.gen

  (* `algsub ctx args` invokes PARI/GP `algsub` via `lib/math/ncalg` `AssocAlg (algsub)`.

     Equivalents: PARI/GP `algsub`. *)
  val algsub : PariGen.ctx -> args -> PariGen.gen

  (* `algsubalg ctx args` invokes PARI/GP `algsubalg` via `lib/math/ncalg` `AssocAlg (algsubalg)`.

     Equivalents: PARI/GP `algsubalg`. *)
  val algsubalg : PariGen.ctx -> args -> PariGen.gen

  (* `algtableinit ctx args` invokes PARI/GP `algtableinit` via `lib/math/ncalg` `AssocAlg (algtableinit)`.

     Equivalents: PARI/GP `algtableinit`. *)
  val algtableinit : PariGen.ctx -> args -> PariGen.gen

  (* `algtensor ctx args` invokes PARI/GP `algtensor` via `lib/math/ncalg` `AssocAlg (algtensor)`.

     Equivalents: PARI/GP `algtensor`. *)
  val algtensor : PariGen.ctx -> args -> PariGen.gen

  (* `algtomatrix ctx args` invokes PARI/GP `algtomatrix` via `lib/math/ncalg` `AssocAlg (algtomatrix)`.

     Equivalents: PARI/GP `algtomatrix`. *)
  val algtomatrix : PariGen.ctx -> args -> PariGen.gen

  (* `algtrace ctx args` invokes PARI/GP `algtrace` via `lib/math/ncalg` `AssocAlg (algtrace)`.

     Equivalents: PARI/GP `algtrace`. *)
  val algtrace : PariGen.ctx -> args -> PariGen.gen

  (* `algtype ctx args` invokes PARI/GP `algtype` via `lib/math/ncalg` `AssocAlg (algtype)`.

     Equivalents: PARI/GP `algtype`. *)
  val algtype : PariGen.ctx -> args -> PariGen.gen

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

  (* ---- Conversions (63 functions) ---- *)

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

  (* `conjvec ctx args` invokes PARI/GP `conjvec` via `lib/math/nf` `Nf` (`eltEmbed`).

     Equivalents: PARI/GP `conjvec`. *)
  val conjvec : PariGen.ctx -> args -> PariGen.gen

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

  (* ---- Elliptic curves (95 functions) ---- *)

  (* `ell2cover ctx args` invokes PARI/GP `ell2cover` via `lib/math/curve` `Ell (ell2cover)`.

     Equivalents: PARI/GP `ell2cover`. *)
  val ell2cover : PariGen.ctx -> args -> PariGen.gen

  (* `ellL1 ctx args` invokes PARI/GP `ellL1` via `lib/math/curve` `Ell (ellL1)`.

     Equivalents: PARI/GP `ellL1`. *)
  val ellL1 : PariGen.ctx -> args -> PariGen.gen

  (* `elladd ctx args` invokes PARI/GP `elladd` via `lib/math/curve` `Ell (elladd)`.

     Equivalents: PARI/GP `elladd`. *)
  val elladd : PariGen.ctx -> args -> PariGen.gen

  (* `ellak ctx args` invokes PARI/GP `ellak` via `lib/math/curve` `Ell (ellak)`.

     Equivalents: PARI/GP `ellak`. *)
  val ellak : PariGen.ctx -> args -> PariGen.gen

  (* `ellan ctx args` invokes PARI/GP `ellan` via `lib/math/curve` `Ell (ellan)`.

     Equivalents: PARI/GP `ellan`. *)
  val ellan : PariGen.ctx -> args -> PariGen.gen

  (* `ellanalyticrank ctx args` invokes PARI/GP `ellanalyticrank` via `lib/math/curve` `Ell (ellanalyticrank)`.

     Equivalents: PARI/GP `ellanalyticrank`. *)
  val ellanalyticrank : PariGen.ctx -> args -> PariGen.gen

  (* `ellap ctx args` invokes PARI/GP `ellap` via `lib/math/curve` `Ell (ellap)`.

     Equivalents: PARI/GP `ellap`. *)
  val ellap : PariGen.ctx -> args -> PariGen.gen

  (* `ellbil ctx args` invokes PARI/GP `ellbil` via `lib/math/curve` `Ell (ellbil)`.

     Equivalents: PARI/GP `ellbil`. *)
  val ellbil : PariGen.ctx -> args -> PariGen.gen

  (* `ellbsd ctx args` invokes PARI/GP `ellbsd` via `lib/math/curve` `Ell (ellbsd)`.

     Equivalents: PARI/GP `ellbsd`. *)
  val ellbsd : PariGen.ctx -> args -> PariGen.gen

  (* `ellcard ctx args` invokes PARI/GP `ellcard` via `lib/math/curve` `Ell (ellcard)`.

     Equivalents: PARI/GP `ellcard`. *)
  val ellcard : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangecompose ctx args` invokes PARI/GP `ellchangecompose` via `lib/math/curve` `Ell (ellchangecompose)`.

     Equivalents: PARI/GP `ellchangecompose`. *)
  val ellchangecompose : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangecurve ctx args` invokes PARI/GP `ellchangecurve` via `lib/math/curve` `Ell (ellchangecurve)`.

     Equivalents: PARI/GP `ellchangecurve`. *)
  val ellchangecurve : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangeinvert ctx args` invokes PARI/GP `ellchangeinvert` via `lib/math/curve` `Ell (ellchangeinvert)`.

     Equivalents: PARI/GP `ellchangeinvert`. *)
  val ellchangeinvert : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangepoint ctx args` invokes PARI/GP `ellchangepoint` via `lib/math/curve` `Ell (ellchangepoint)`.

     Equivalents: PARI/GP `ellchangepoint`. *)
  val ellchangepoint : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangepointinv ctx args` invokes PARI/GP `ellchangepointinv` via `lib/math/curve` `Ell (ellchangepointinv)`.

     Equivalents: PARI/GP `ellchangepointinv`. *)
  val ellchangepointinv : PariGen.ctx -> args -> PariGen.gen

  (* `ellcharpoly ctx args` invokes PARI/GP `ellcharpoly` via `lib/math/curve` `Ell (ellcharpoly)`.

     Equivalents: PARI/GP `ellcharpoly`. *)
  val ellcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `ellconvertname ctx args` invokes PARI/GP `ellconvertname` via `lib/math/curve` `EllDb (ellconvertname)`.

     Equivalents: PARI/GP `ellconvertname`. *)
  val ellconvertname : PariGen.ctx -> args -> PariGen.gen

  (* `elldivpol ctx args` invokes PARI/GP `elldivpol` via `lib/math/curve` `Ell (elldivpol)`.

     Equivalents: PARI/GP `elldivpol`. *)
  val elldivpol : PariGen.ctx -> args -> PariGen.gen

  (* `elleisnum ctx args` invokes PARI/GP `elleisnum` via `lib/math/curve` `Ell (elleisnum)`.

     Equivalents: PARI/GP `elleisnum`. *)
  val elleisnum : PariGen.ctx -> args -> PariGen.gen

  (* `elleta ctx args` invokes PARI/GP `elleta` via `lib/math/curve` `Ell (elleta)`.

     Equivalents: PARI/GP `elleta`. *)
  val elleta : PariGen.ctx -> args -> PariGen.gen

  (* `ellformaldifferential ctx args` invokes PARI/GP `ellformaldifferential` via `lib/math/curve` `Ell (ellformaldifferential)`.

     Equivalents: PARI/GP `ellformaldifferential`. *)
  val ellformaldifferential : PariGen.ctx -> args -> PariGen.gen

  (* `ellformalexp ctx args` invokes PARI/GP `ellformalexp` via `lib/math/curve` `Ell (ellformalexp)`.

     Equivalents: PARI/GP `ellformalexp`. *)
  val ellformalexp : PariGen.ctx -> args -> PariGen.gen

  (* `ellformallog ctx args` invokes PARI/GP `ellformallog` via `lib/math/curve` `Ell (ellformallog)`.

     Equivalents: PARI/GP `ellformallog`. *)
  val ellformallog : PariGen.ctx -> args -> PariGen.gen

  (* `ellformalpoint ctx args` invokes PARI/GP `ellformalpoint` via `lib/math/curve` `Ell (ellformalpoint)`.

     Equivalents: PARI/GP `ellformalpoint`. *)
  val ellformalpoint : PariGen.ctx -> args -> PariGen.gen

  (* `ellformalw ctx args` invokes PARI/GP `ellformalw` via `lib/math/curve` `Ell (ellformalw)`.

     Equivalents: PARI/GP `ellformalw`. *)
  val ellformalw : PariGen.ctx -> args -> PariGen.gen

  (* `ellfromeqn ctx args` invokes PARI/GP `ellfromeqn` via `lib/math/curve` `Ell (ellfromeqn)`.

     Equivalents: PARI/GP `ellfromeqn`. *)
  val ellfromeqn : PariGen.ctx -> args -> PariGen.gen

  (* `ellfromj ctx args` invokes PARI/GP `ellfromj` via `lib/math/curve` `Ell (ellfromj)`.

     Equivalents: PARI/GP `ellfromj`. *)
  val ellfromj : PariGen.ctx -> args -> PariGen.gen

  (* `ellgenerators ctx args` invokes PARI/GP `ellgenerators` via `lib/math/curve` `Ell (ellgenerators)`.

     Equivalents: PARI/GP `ellgenerators`. *)
  val ellgenerators : PariGen.ctx -> args -> PariGen.gen

  (* `ellglobalred ctx args` invokes PARI/GP `ellglobalred` via `lib/math/curve` `Ell (ellglobalred)`.

     Equivalents: PARI/GP `ellglobalred`. *)
  val ellglobalred : PariGen.ctx -> args -> PariGen.gen

  (* `ellgroup ctx args` invokes PARI/GP `ellgroup` via `lib/math/curve` `Ell (ellgroup)`.

     Equivalents: PARI/GP `ellgroup`. *)
  val ellgroup : PariGen.ctx -> args -> PariGen.gen

  (* `ellheegner ctx args` invokes PARI/GP `ellheegner` via `lib/math/curve` `Ell (ellheegner)`.

     Equivalents: PARI/GP `ellheegner`. *)
  val ellheegner : PariGen.ctx -> args -> PariGen.gen

  (* `ellheegnertwist ctx args` invokes PARI/GP `ellheegnertwist` via `lib/math/curve` `Ell (ellheegnertwist)`.

     Equivalents: PARI/GP `ellheegnertwist`. *)
  val ellheegnertwist : PariGen.ctx -> args -> PariGen.gen

  (* `ellheight ctx args` invokes PARI/GP `ellheight` via `lib/math/curve` `Ell (ellheight)`.

     Equivalents: PARI/GP `ellheight`. *)
  val ellheight : PariGen.ctx -> args -> PariGen.gen

  (* `ellheightmatrix ctx args` invokes PARI/GP `ellheightmatrix` via `lib/math/curve` `Ell (ellheightmatrix)`.

     Equivalents: PARI/GP `ellheightmatrix`. *)
  val ellheightmatrix : PariGen.ctx -> args -> PariGen.gen

  (* `ellidentify ctx args` invokes PARI/GP `ellidentify` via `lib/math/curve` `EllDb (ellidentify)`.

     Equivalents: PARI/GP `ellidentify`. *)
  val ellidentify : PariGen.ctx -> args -> PariGen.gen

  (* `ellinit ctx args` invokes PARI/GP `ellinit` via `lib/math/curve` `Ell (ellinit)`.

     Equivalents: PARI/GP `ellinit`. *)
  val ellinit : PariGen.ctx -> args -> PariGen.gen

  (* `ellintegralmodel ctx args` invokes PARI/GP `ellintegralmodel` via `lib/math/curve` `Ell (ellintegralmodel)`.

     Equivalents: PARI/GP `ellintegralmodel`. *)
  val ellintegralmodel : PariGen.ctx -> args -> PariGen.gen

  (* `elliscm ctx args` invokes PARI/GP `elliscm` via `lib/math/curve` `Ell (elliscm)`.

     Equivalents: PARI/GP `elliscm`. *)
  val elliscm : PariGen.ctx -> args -> PariGen.gen

  (* `ellisdivisible ctx args` invokes PARI/GP `ellisdivisible` via `lib/math/curve` `Ell (ellisdivisible)`.

     Equivalents: PARI/GP `ellisdivisible`. *)
  val ellisdivisible : PariGen.ctx -> args -> PariGen.gen

  (* `ellisisom ctx args` invokes PARI/GP `ellisisom` via `lib/math/curve` `Ell (ellisisom)`.

     Equivalents: PARI/GP `ellisisom`. *)
  val ellisisom : PariGen.ctx -> args -> PariGen.gen

  (* `ellisogeny ctx args` invokes PARI/GP `ellisogeny` via `lib/math/curve` `Ell (ellisogeny)`.

     Equivalents: PARI/GP `ellisogeny`. *)
  val ellisogeny : PariGen.ctx -> args -> PariGen.gen

  (* `ellisogenyapply ctx args` invokes PARI/GP `ellisogenyapply` via `lib/math/curve` `Ell (ellisogenyapply)`.

     Equivalents: PARI/GP `ellisogenyapply`. *)
  val ellisogenyapply : PariGen.ctx -> args -> PariGen.gen

  (* `ellisomat ctx args` invokes PARI/GP `ellisomat` via `lib/math/curve` `Ell (ellisomat)`.

     Equivalents: PARI/GP `ellisomat`. *)
  val ellisomat : PariGen.ctx -> args -> PariGen.gen

  (* `ellisoncurve ctx args` invokes PARI/GP `ellisoncurve` via `lib/math/curve` `Ell (ellisoncurve)`.

     Equivalents: PARI/GP `ellisoncurve`. *)
  val ellisoncurve : PariGen.ctx -> args -> PariGen.gen

  (* `ellisotree ctx args` invokes PARI/GP `ellisotree` via `lib/math/curve` `Ell (ellisotree)`.

     Equivalents: PARI/GP `ellisotree`. *)
  val ellisotree : PariGen.ctx -> args -> PariGen.gen

  (* `ellissupersingular ctx args` invokes PARI/GP `ellissupersingular` via `lib/math/curve` `Ell (ellissupersingular)`.

     Equivalents: PARI/GP `ellissupersingular`. *)
  val ellissupersingular : PariGen.ctx -> args -> PariGen.gen

  (* `ellj ctx args` invokes PARI/GP `ellj` via `lib/math/curve` `Ell (ellj)`.

     Equivalents: PARI/GP `ellj`. *)
  val ellj : PariGen.ctx -> args -> PariGen.gen

  (* `elllocalred ctx args` invokes PARI/GP `elllocalred` via `lib/math/curve` `Ell (elllocalred)`.

     Equivalents: PARI/GP `elllocalred`. *)
  val elllocalred : PariGen.ctx -> args -> PariGen.gen

  (* `elllog ctx args` invokes PARI/GP `elllog` via `lib/math/curve` `Ell (elllog)`.

     Equivalents: PARI/GP `elllog`. *)
  val elllog : PariGen.ctx -> args -> PariGen.gen

  (* `elllseries ctx args` invokes PARI/GP `elllseries` via `lib/math/curve` `Ell (elllseries)`.

     Equivalents: PARI/GP `elllseries`. *)
  val elllseries : PariGen.ctx -> args -> PariGen.gen

  (* `ellmaninconstant ctx args` invokes PARI/GP `ellmaninconstant` via `lib/math/curve` `Ell (ellmaninconstant)`.

     Equivalents: PARI/GP `ellmaninconstant`. *)
  val ellmaninconstant : PariGen.ctx -> args -> PariGen.gen

  (* `ellminimaldisc ctx args` invokes PARI/GP `ellminimaldisc` via `lib/math/curve` `Ell (ellminimaldisc)`.

     Equivalents: PARI/GP `ellminimaldisc`. *)
  val ellminimaldisc : PariGen.ctx -> args -> PariGen.gen

  (* `ellminimalmodel ctx args` invokes PARI/GP `ellminimalmodel` via `lib/math/curve` `Ell (ellminimalmodel)`.

     Equivalents: PARI/GP `ellminimalmodel`. *)
  val ellminimalmodel : PariGen.ctx -> args -> PariGen.gen

  (* `ellminimaltwist ctx args` invokes PARI/GP `ellminimaltwist` via `lib/math/curve` `Ell (ellminimaltwist)`.

     Equivalents: PARI/GP `ellminimaltwist`. *)
  val ellminimaltwist : PariGen.ctx -> args -> PariGen.gen

  (* `ellmoddegree ctx args` invokes PARI/GP `ellmoddegree` via `lib/math/curve` `Ell (ellmoddegree)`.

     Equivalents: PARI/GP `ellmoddegree`. *)
  val ellmoddegree : PariGen.ctx -> args -> PariGen.gen

  (* `ellmodulareqn ctx args` invokes PARI/GP `ellmodulareqn` via `lib/math/curve` `Ell (ellmodulareqn)`.

     Equivalents: PARI/GP `ellmodulareqn`. *)
  val ellmodulareqn : PariGen.ctx -> args -> PariGen.gen

  (* `ellmul ctx args` invokes PARI/GP `ellmul` via `lib/math/curve` `Ell (ellmul)`.

     Equivalents: PARI/GP `ellmul`. *)
  val ellmul : PariGen.ctx -> args -> PariGen.gen

  (* `ellneg ctx args` invokes PARI/GP `ellneg` via `lib/math/curve` `Ell (ellneg)`.

     Equivalents: PARI/GP `ellneg`. *)
  val ellneg : PariGen.ctx -> args -> PariGen.gen

  (* `ellnonsingularmultiple ctx args` invokes PARI/GP `ellnonsingularmultiple` via `lib/math/curve` `Ell (ellnonsingularmultiple)`.

     Equivalents: PARI/GP `ellnonsingularmultiple`. *)
  val ellnonsingularmultiple : PariGen.ctx -> args -> PariGen.gen

  (* `ellorder ctx args` invokes PARI/GP `ellorder` via `lib/math/curve` `Ell (ellorder)`.

     Equivalents: PARI/GP `ellorder`. *)
  val ellorder : PariGen.ctx -> args -> PariGen.gen

  (* `ellordinate ctx args` invokes PARI/GP `ellordinate` via `lib/math/curve` `Ell (ellordinate)`.

     Equivalents: PARI/GP `ellordinate`. *)
  val ellordinate : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicL ctx args` invokes PARI/GP `ellpadicL` via `lib/math/modform` `ModSym (ellpadicL)`.

     Equivalents: PARI/GP `ellpadicL`. *)
  val ellpadicL : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicbsd ctx args` invokes PARI/GP `ellpadicbsd` via `lib/math/modform` `ModSym (ellpadicbsd)`.

     Equivalents: PARI/GP `ellpadicbsd`. *)
  val ellpadicbsd : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicfrobenius ctx args` invokes PARI/GP `ellpadicfrobenius` via `lib/math/curve` `Ell (ellpadicfrobenius)`.

     Equivalents: PARI/GP `ellpadicfrobenius`. *)
  val ellpadicfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicheight ctx args` invokes PARI/GP `ellpadicheight` via `lib/math/curve` `Ell (ellpadicheight)`.

     Equivalents: PARI/GP `ellpadicheight`. *)
  val ellpadicheight : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicheightmatrix ctx args` invokes PARI/GP `ellpadicheightmatrix` via `lib/math/curve` `Ell (ellpadicheightmatrix)`.

     Equivalents: PARI/GP `ellpadicheightmatrix`. *)
  val ellpadicheightmatrix : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadiclambdamu ctx args` invokes PARI/GP `ellpadiclambdamu` via `lib/math/modform` `ModSym (ellpadiclambdamu)`.

     Equivalents: PARI/GP `ellpadiclambdamu`. *)
  val ellpadiclambdamu : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadiclog ctx args` invokes PARI/GP `ellpadiclog` via `lib/math/curve` `Ell (ellpadiclog)`.

     Equivalents: PARI/GP `ellpadiclog`. *)
  val ellpadiclog : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicregulator ctx args` invokes PARI/GP `ellpadicregulator` via `lib/math/curve` `Ell (ellpadicregulator)`.

     Equivalents: PARI/GP `ellpadicregulator`. *)
  val ellpadicregulator : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadics2 ctx args` invokes PARI/GP `ellpadics2` via `lib/math/curve` `Ell (ellpadics2)`.

     Equivalents: PARI/GP `ellpadics2`. *)
  val ellpadics2 : PariGen.ctx -> args -> PariGen.gen

  (* `ellperiods ctx args` invokes PARI/GP `ellperiods` via `lib/math/curve` `Ell (ellperiods)`.

     Equivalents: PARI/GP `ellperiods`. *)
  val ellperiods : PariGen.ctx -> args -> PariGen.gen

  (* `ellpointtoz ctx args` invokes PARI/GP `ellpointtoz` via `lib/math/curve` `Ell (ellpointtoz)`.

     Equivalents: PARI/GP `ellpointtoz`. *)
  val ellpointtoz : PariGen.ctx -> args -> PariGen.gen

  (* `ellpow ctx args` invokes PARI/GP `ellpow` via `lib/math/curve` `Ell (ellpow)`.

     Equivalents: PARI/GP `ellpow`. *)
  val ellpow : PariGen.ctx -> args -> PariGen.gen

  (* `ellrank ctx args` invokes PARI/GP `ellrank` via `lib/math/curve` `Ell (ellrank)`.

     Equivalents: PARI/GP `ellrank`. *)
  val ellrank : PariGen.ctx -> args -> PariGen.gen

  (* `ellrankinit ctx args` invokes PARI/GP `ellrankinit` via `lib/math/curve` `Ell (ellrankinit)`.

     Equivalents: PARI/GP `ellrankinit`. *)
  val ellrankinit : PariGen.ctx -> args -> PariGen.gen

  (* `ellratpoints ctx args` invokes PARI/GP `ellratpoints` via `lib/math/curve` `Ell (ellratpoints)`.

     Equivalents: PARI/GP `ellratpoints`. *)
  val ellratpoints : PariGen.ctx -> args -> PariGen.gen

  (* `ellrootno ctx args` invokes PARI/GP `ellrootno` via `lib/math/curve` `Ell (ellrootno)`.

     Equivalents: PARI/GP `ellrootno`. *)
  val ellrootno : PariGen.ctx -> args -> PariGen.gen

  (* `ellsaturation ctx args` invokes PARI/GP `ellsaturation` via `lib/math/curve` `Ell (ellsaturation)`.

     Equivalents: PARI/GP `ellsaturation`. *)
  val ellsaturation : PariGen.ctx -> args -> PariGen.gen

  (* `ellsea ctx args` invokes PARI/GP `ellsea` via `lib/math/curve` `Ell (ellsea)`.

     Equivalents: PARI/GP `ellsea`. *)
  val ellsea : PariGen.ctx -> args -> PariGen.gen

  (* `ellsearch ctx args` invokes PARI/GP `ellsearch` via `lib/math/curve` `EllDb (ellsearch)`.

     Equivalents: PARI/GP `ellsearch`. *)
  val ellsearch : PariGen.ctx -> args -> PariGen.gen

  (* `ellsigma ctx args` invokes PARI/GP `ellsigma` via `lib/math/curve` `Ell (ellsigma)`.

     Equivalents: PARI/GP `ellsigma`. *)
  val ellsigma : PariGen.ctx -> args -> PariGen.gen

  (* `ellsub ctx args` invokes PARI/GP `ellsub` via `lib/math/curve` `Ell (ellsub)`.

     Equivalents: PARI/GP `ellsub`. *)
  val ellsub : PariGen.ctx -> args -> PariGen.gen

  (* `ellsupersingularj ctx args` invokes PARI/GP `ellsupersingularj` via `lib/math/curve` `Ell (ellsupersingularj)`.

     Equivalents: PARI/GP `ellsupersingularj`. *)
  val ellsupersingularj : PariGen.ctx -> args -> PariGen.gen

  (* `elltamagawa ctx args` invokes PARI/GP `elltamagawa` via `lib/math/curve` `Ell (elltamagawa)`.

     Equivalents: PARI/GP `elltamagawa`. *)
  val elltamagawa : PariGen.ctx -> args -> PariGen.gen

  (* `elltaniyama ctx args` invokes PARI/GP `elltaniyama` via `lib/math/curve` `Ell (elltaniyama)`.

     Equivalents: PARI/GP `elltaniyama`. *)
  val elltaniyama : PariGen.ctx -> args -> PariGen.gen

  (* `elltatepairing ctx args` invokes PARI/GP `elltatepairing` via `lib/math/curve` `Ell (elltatepairing)`.

     Equivalents: PARI/GP `elltatepairing`. *)
  val elltatepairing : PariGen.ctx -> args -> PariGen.gen

  (* `elltors ctx args` invokes PARI/GP `elltors` via `lib/math/curve` `Ell (elltors)`.

     Equivalents: PARI/GP `elltors`. *)
  val elltors : PariGen.ctx -> args -> PariGen.gen

  (* `elltrace ctx args` invokes PARI/GP `elltrace` via `lib/math/curve` `Ell (elltrace)`.

     Equivalents: PARI/GP `elltrace`. *)
  val elltrace : PariGen.ctx -> args -> PariGen.gen

  (* `elltwist ctx args` invokes PARI/GP `elltwist` via `lib/math/curve` `Ell (elltwist)`.

     Equivalents: PARI/GP `elltwist`. *)
  val elltwist : PariGen.ctx -> args -> PariGen.gen

  (* `ellweilcurve ctx args` invokes PARI/GP `ellweilcurve` via `lib/math/modform` `ModSym (ellweilcurve)`.

     Equivalents: PARI/GP `ellweilcurve`. *)
  val ellweilcurve : PariGen.ctx -> args -> PariGen.gen

  (* `ellweilpairing ctx args` invokes PARI/GP `ellweilpairing` via `lib/math/curve` `Ell (ellweilpairing)`.

     Equivalents: PARI/GP `ellweilpairing`. *)
  val ellweilpairing : PariGen.ctx -> args -> PariGen.gen

  (* `ellwp ctx args` invokes PARI/GP `ellwp` via `lib/math/curve` `Ell (ellwp)`.

     Equivalents: PARI/GP `ellwp`. *)
  val ellwp : PariGen.ctx -> args -> PariGen.gen

  (* `ellxn ctx args` invokes PARI/GP `ellxn` via `lib/math/curve` `Ell (ellxn)`.

     Equivalents: PARI/GP `ellxn`. *)
  val ellxn : PariGen.ctx -> args -> PariGen.gen

  (* `ellzeta ctx args` invokes PARI/GP `ellzeta` via `lib/math/curve` `Ell (ellzeta)`.

     Equivalents: PARI/GP `ellzeta`. *)
  val ellzeta : PariGen.ctx -> args -> PariGen.gen

  (* `ellztopoint ctx args` invokes PARI/GP `ellztopoint` via `lib/math/curve` `Ell (ellztopoint)`.

     Equivalents: PARI/GP `ellztopoint`. *)
  val ellztopoint : PariGen.ctx -> args -> PariGen.gen

  (* ---- Hyperelliptic curves (21 functions) ---- *)

  (* `genus2charpoly ctx args` invokes PARI/GP `genus2charpoly` via `lib/math/curve` `Hyperell (genus2charpoly)`.

     Equivalents: PARI/GP `genus2charpoly`. *)
  val genus2charpoly : PariGen.ctx -> args -> PariGen.gen

  (* `genus2igusa ctx args` invokes PARI/GP `genus2igusa` via `lib/math/curve` `Hyperell (genus2igusa)`.

     Equivalents: PARI/GP `genus2igusa`. *)
  val genus2igusa : PariGen.ctx -> args -> PariGen.gen

  (* `genus2red ctx args` invokes PARI/GP `genus2red` via `lib/math/curve` `Hyperell (genus2red)`.

     Equivalents: PARI/GP `genus2red`. *)
  val genus2red : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellauto ctx args` invokes PARI/GP `hyperellauto` via `lib/math/curve` `Hyperell (hyperellauto)`.

     Equivalents: PARI/GP `hyperellauto`. *)
  val hyperellauto : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangecompose ctx args` invokes PARI/GP `hyperellchangecompose` via `lib/math/curve` `Hyperell (hyperellchangecompose)`.

     Equivalents: PARI/GP `hyperellchangecompose`. *)
  val hyperellchangecompose : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangecurve ctx args` invokes PARI/GP `hyperellchangecurve` via `lib/math/curve` `Hyperell (hyperellchangecurve)`.

     Equivalents: PARI/GP `hyperellchangecurve`. *)
  val hyperellchangecurve : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangeinvert ctx args` invokes PARI/GP `hyperellchangeinvert` via `lib/math/curve` `Hyperell (hyperellchangeinvert)`.

     Equivalents: PARI/GP `hyperellchangeinvert`. *)
  val hyperellchangeinvert : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangepoint ctx args` invokes PARI/GP `hyperellchangepoint` via `lib/math/curve` `Hyperell (hyperellchangepoint)`.

     Equivalents: PARI/GP `hyperellchangepoint`. *)
  val hyperellchangepoint : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangepointinv ctx args` invokes PARI/GP `hyperellchangepointinv` via `lib/math/curve` `Hyperell (hyperellchangepointinv)`.

     Equivalents: PARI/GP `hyperellchangepointinv`. *)
  val hyperellchangepointinv : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellcharpoly ctx args` invokes PARI/GP `hyperellcharpoly` via `lib/math/curve` `Hyperell (hyperellcharpoly)`.

     Equivalents: PARI/GP `hyperellcharpoly`. *)
  val hyperellcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `hyperelldisc ctx args` invokes PARI/GP `hyperelldisc` via `lib/math/curve` `Hyperell (hyperelldisc)`.

     Equivalents: PARI/GP `hyperelldisc`. *)
  val hyperelldisc : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellextremalmodels ctx args` invokes PARI/GP `hyperellextremalmodels` via `lib/math/curve` `Hyperell (hyperellextremalmodels)`.

     Equivalents: PARI/GP `hyperellextremalmodels`. *)
  val hyperellextremalmodels : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellisisom ctx args` invokes PARI/GP `hyperellisisom` via `lib/math/curve` `Hyperell (hyperellisisom)`.

     Equivalents: PARI/GP `hyperellisisom`. *)
  val hyperellisisom : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellisoncurve ctx args` invokes PARI/GP `hyperellisoncurve` via `lib/math/curve` `Hyperell (hyperellisoncurve)`.

     Equivalents: PARI/GP `hyperellisoncurve`. *)
  val hyperellisoncurve : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellminimaldisc ctx args` invokes PARI/GP `hyperellminimaldisc` via `lib/math/curve` `Hyperell (hyperellminimaldisc)`.

     Equivalents: PARI/GP `hyperellminimaldisc`. *)
  val hyperellminimaldisc : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellminimalmodel ctx args` invokes PARI/GP `hyperellminimalmodel` via `lib/math/curve` `Hyperell (hyperellminimalmodel)`.

     Equivalents: PARI/GP `hyperellminimalmodel`. *)
  val hyperellminimalmodel : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellordinate ctx args` invokes PARI/GP `hyperellordinate` via `lib/math/curve` `Hyperell (hyperellordinate)`.

     Equivalents: PARI/GP `hyperellordinate`. *)
  val hyperellordinate : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellpadicfrobenius ctx args` invokes PARI/GP `hyperellpadicfrobenius` via `lib/math/curve` `Hyperell (hyperellpadicfrobenius)`.

     Equivalents: PARI/GP `hyperellpadicfrobenius`. *)
  val hyperellpadicfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellperiods ctx args` invokes PARI/GP `hyperellperiods` via `lib/math/curve` `Hyperell (hyperellperiods)`.

     Equivalents: PARI/GP `hyperellperiods`. *)
  val hyperellperiods : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellratpoints ctx args` invokes PARI/GP `hyperellratpoints` via `lib/math/curve` `Hyperell (hyperellratpoints)`.

     Equivalents: PARI/GP `hyperellratpoints`. *)
  val hyperellratpoints : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellred ctx args` invokes PARI/GP `hyperellred` via `lib/math/curve` `Hyperell (hyperellred)`.

     Equivalents: PARI/GP `hyperellred`. *)
  val hyperellred : PariGen.ctx -> args -> PariGen.gen

  (* ---- Hypergeometric motives (12 functions) ---- *)

  (* `hgmalpha ctx args` invokes PARI/GP `hgmalpha` via `lib/math/lfun` `Hgm (hgmalpha)`.

     Equivalents: PARI/GP `hgmalpha`. *)
  val hgmalpha : PariGen.ctx -> args -> PariGen.gen

  (* `hgmbydegree ctx args` invokes PARI/GP `hgmbydegree` via `lib/math/lfun` `Hgm (hgmbydegree)`.

     Equivalents: PARI/GP `hgmbydegree`. *)
  val hgmbydegree : PariGen.ctx -> args -> PariGen.gen

  (* `hgmcoef ctx args` invokes PARI/GP `hgmcoef` via `lib/math/lfun` `Hgm (hgmcoef)`.

     Equivalents: PARI/GP `hgmcoef`. *)
  val hgmcoef : PariGen.ctx -> args -> PariGen.gen

  (* `hgmcoefs ctx args` invokes PARI/GP `hgmcoefs` via `lib/math/lfun` `Hgm (hgmcoefs)`.

     Equivalents: PARI/GP `hgmcoefs`. *)
  val hgmcoefs : PariGen.ctx -> args -> PariGen.gen

  (* `hgmcyclo ctx args` invokes PARI/GP `hgmcyclo` via `lib/math/lfun` `Hgm (hgmcyclo)`.

     Equivalents: PARI/GP `hgmcyclo`. *)
  val hgmcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `hgmeulerfactor ctx args` invokes PARI/GP `hgmeulerfactor` via `lib/math/lfun` `Hgm (hgmeulerfactor)`.

     Equivalents: PARI/GP `hgmeulerfactor`. *)
  val hgmeulerfactor : PariGen.ctx -> args -> PariGen.gen

  (* `hgmgamma ctx args` invokes PARI/GP `hgmgamma` via `lib/math/lfun` `Hgm (hgmgamma)`.

     Equivalents: PARI/GP `hgmgamma`. *)
  val hgmgamma : PariGen.ctx -> args -> PariGen.gen

  (* `hgminit ctx args` invokes PARI/GP `hgminit` via `lib/math/lfun` `Hgm (hgminit)`.

     Equivalents: PARI/GP `hgminit`. *)
  val hgminit : PariGen.ctx -> args -> PariGen.gen

  (* `hgmissymmetrical ctx args` invokes PARI/GP `hgmissymmetrical` via `lib/math/lfun` `Hgm (hgmissymmetrical)`.

     Equivalents: PARI/GP `hgmissymmetrical`. *)
  val hgmissymmetrical : PariGen.ctx -> args -> PariGen.gen

  (* `hgmparams ctx args` invokes PARI/GP `hgmparams` via `lib/math/lfun` `Hgm (hgmparams)`.

     Equivalents: PARI/GP `hgmparams`. *)
  val hgmparams : PariGen.ctx -> args -> PariGen.gen

  (* `hgmtwist ctx args` invokes PARI/GP `hgmtwist` via `lib/math/lfun` `Hgm (hgmtwist)`.

     Equivalents: PARI/GP `hgmtwist`. *)
  val hgmtwist : PariGen.ctx -> args -> PariGen.gen

  (* `lfunhgm ctx args` invokes PARI/GP `lfunhgm` via `lib/math/lfun` `Hgm (lfunhgm)`.

     Equivalents: PARI/GP `lfunhgm`. *)
  val lfunhgm : PariGen.ctx -> args -> PariGen.gen

  (* ---- L functions (29 functions) ---- *)

  (* `lfun ctx args` invokes PARI/GP `lfun` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfun)`.

     Equivalents: PARI/GP `lfun`. *)
  val lfun : PariGen.ctx -> args -> PariGen.gen

  (* `lfunan ctx args` invokes PARI/GP `lfunan` via `lib/math/lfun` `LFun (lfunan)`.

     Equivalents: PARI/GP `lfunan`. *)
  val lfunan : PariGen.ctx -> args -> PariGen.gen

  (* `lfunartin ctx args` invokes PARI/GP `lfunartin` via `lib/math/lfun` `LFun (lfunartin)`.

     Equivalents: PARI/GP `lfunartin`. *)
  val lfunartin : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncheckfeq ctx args` invokes PARI/GP `lfuncheckfeq` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncheckfeq)`.

     Equivalents: PARI/GP `lfuncheckfeq`. *)
  val lfuncheckfeq : PariGen.ctx -> args -> PariGen.gen

  (* `lfunconductor ctx args` invokes PARI/GP `lfunconductor` via `lib/math/lfun` `LFun (lfunconductor)`.

     Equivalents: PARI/GP `lfunconductor`. *)
  val lfunconductor : PariGen.ctx -> args -> PariGen.gen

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

  (* `lfunetaquo ctx args` invokes PARI/GP `lfunetaquo` via `lib/math/lfun` `LFun (lfunetaquo)`.

     Equivalents: PARI/GP `lfunetaquo`. *)
  val lfunetaquo : PariGen.ctx -> args -> PariGen.gen

  (* `lfuneuler ctx args` invokes PARI/GP `lfuneuler` via `lib/math/lfun` `LFun (lfuneuler)`.

     Equivalents: PARI/GP `lfuneuler`. *)
  val lfuneuler : PariGen.ctx -> args -> PariGen.gen

  (* `lfungenus2 ctx args` invokes PARI/GP `lfungenus2` via `lib/math/lfun` `LFun (lfungenus2)`.

     Equivalents: PARI/GP `lfungenus2`. *)
  val lfungenus2 : PariGen.ctx -> args -> PariGen.gen

  (* `lfunhardy ctx args` invokes PARI/GP `lfunhardy` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunhardy)`.

     Equivalents: PARI/GP `lfunhardy`. *)
  val lfunhardy : PariGen.ctx -> args -> PariGen.gen

  (* `lfuninit ctx args` invokes PARI/GP `lfuninit` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuninit)`.

     Equivalents: PARI/GP `lfuninit`. *)
  val lfuninit : PariGen.ctx -> args -> PariGen.gen

  (* `lfunlambda ctx args` invokes PARI/GP `lfunlambda` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunlambda)`.

     Equivalents: PARI/GP `lfunlambda`. *)
  val lfunlambda : PariGen.ctx -> args -> PariGen.gen

  (* `lfunlarge ctx args` invokes PARI/GP `_parsumprimefun_worker` via `lib/math/lfun` `LFun (lfunlarge)`.

     Equivalents: PARI/GP `_parsumprimefun_worker`. *)
  val lfunlarge : PariGen.ctx -> args -> PariGen.gen

  (* `lfunmfspec ctx args` invokes PARI/GP `lfunmfspec` via `lib/math/lfun` `LFun (lfunmfspec)`.

     Equivalents: PARI/GP `lfunmfspec`. *)
  val lfunmfspec : PariGen.ctx -> args -> PariGen.gen

  (* `lfunmul ctx args` invokes PARI/GP `lfunmul` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunmul)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val lfunmul : PariGen.ctx -> args -> PariGen.gen

  (* `lfunorderzero ctx args` invokes PARI/GP `lfunorderzero` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunorderzero)`.

     Equivalents: PARI/GP `lfunorderzero`. *)
  val lfunorderzero : PariGen.ctx -> args -> PariGen.gen

  (* `lfunparams ctx args` invokes PARI/GP `lfunparams` via `lib/math/lfun` `LFun (lfunparams)`.

     Equivalents: PARI/GP `lfunparams`. *)
  val lfunparams : PariGen.ctx -> args -> PariGen.gen

  (* `lfunqf ctx args` invokes PARI/GP `lfunqf` via `lib/math/lfun` `LFun (lfunqf)`.

     Equivalents: PARI/GP `lfunqf`. *)
  val lfunqf : PariGen.ctx -> args -> PariGen.gen

  (* `lfunrootres ctx args` invokes PARI/GP `lfunrootres` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunrootres)`.

     Equivalents: PARI/GP `lfunrootres`. *)
  val lfunrootres : PariGen.ctx -> args -> PariGen.gen

  (* `lfunshift ctx args` invokes PARI/GP `lfunshift` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunshift)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val lfunshift : PariGen.ctx -> args -> PariGen.gen

  (* `lfunsympow ctx args` invokes PARI/GP `lfunsympow` via `lib/math/lfun` `LFun (lfunsympow)`.

     Equivalents: PARI/GP `lfunsympow`. *)
  val lfunsympow : PariGen.ctx -> args -> PariGen.gen

  (* `lfuntheta ctx args` invokes PARI/GP `lfuntheta` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuntheta)`.

     Equivalents: PARI/GP `lfuntheta`. *)
  val lfuntheta : PariGen.ctx -> args -> PariGen.gen

  (* `lfunthetacost ctx args` invokes PARI/GP `lfunthetacost` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetacost)`.

     Equivalents: PARI/GP `lfunthetacost`. *)
  val lfunthetacost : PariGen.ctx -> args -> PariGen.gen

  (* `lfunthetainit ctx args` invokes PARI/GP `lfunthetainit` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetainit)`.

     Equivalents: PARI/GP `lfunthetainit`. *)
  val lfunthetainit : PariGen.ctx -> args -> PariGen.gen

  (* `lfuntwist ctx args` invokes PARI/GP `lfuntwist` via `lib/math/lfun` `LFun (lfuntwist)`.

     Equivalents: PARI/GP `lfuntwist`. *)
  val lfuntwist : PariGen.ctx -> args -> PariGen.gen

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

  (* ---- Member functions (46 functions) ---- *)

  (* `m_a1 ctx x` extracts PARI/GP member `_.a1` from `x` via `lib/math/curve` `Ell accessor (.a1)`.

     Equivalents: PARI/GP `_.a1`. *)
  val m_a1 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a2 ctx x` extracts PARI/GP member `_.a2` from `x` via `lib/math/curve` `Ell accessor (.a2)`.

     Equivalents: PARI/GP `_.a2`. *)
  val m_a2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a3 ctx x` extracts PARI/GP member `_.a3` from `x` via `lib/math/curve` `Ell accessor (.a3)`.

     Equivalents: PARI/GP `_.a3`. *)
  val m_a3 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a4 ctx x` extracts PARI/GP member `_.a4` from `x` via `lib/math/curve` `Ell accessor (.a4)`.

     Equivalents: PARI/GP `_.a4`. *)
  val m_a4 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a6 ctx x` extracts PARI/GP member `_.a6` from `x` via `lib/math/curve` `Ell accessor (.a6)`.

     Equivalents: PARI/GP `_.a6`. *)
  val m_a6 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_area ctx x` extracts PARI/GP member `_.area` from `x` via `lib/math/curve` `Ell accessor (.area)`.

     Equivalents: PARI/GP `_.area`. *)
  val m_area : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b2 ctx x` extracts PARI/GP member `_.b2` from `x` via `lib/math/curve` `Ell accessor (.b2)`.

     Equivalents: PARI/GP `_.b2`. *)
  val m_b2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b4 ctx x` extracts PARI/GP member `_.b4` from `x` via `lib/math/curve` `Ell accessor (.b4)`.

     Equivalents: PARI/GP `_.b4`. *)
  val m_b4 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b6 ctx x` extracts PARI/GP member `_.b6` from `x` via `lib/math/curve` `Ell accessor (.b6)`.

     Equivalents: PARI/GP `_.b6`. *)
  val m_b6 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b8 ctx x` extracts PARI/GP member `_.b8` from `x` via `lib/math/curve` `Ell accessor (.b8)`.

     Equivalents: PARI/GP `_.b8`. *)
  val m_b8 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_bid ctx x` extracts PARI/GP member `_.bid` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.bid)`.

     Equivalents: PARI/GP `_.bid`. *)
  val m_bid : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_bnf ctx x` extracts PARI/GP member `_.bnf` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.bnf)`.

     Equivalents: PARI/GP `_.bnf`. *)
  val m_bnf : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_c4 ctx x` extracts PARI/GP member `_.c4` from `x` via `lib/math/curve` `Ell accessor (.c4)`.

     Equivalents: PARI/GP `_.c4`. *)
  val m_c4 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_c6 ctx x` extracts PARI/GP member `_.c6` from `x` via `lib/math/curve` `Ell accessor (.c6)`.

     Equivalents: PARI/GP `_.c6`. *)
  val m_c6 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_clgp ctx x` extracts PARI/GP member `_.clgp` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.clgp)`.

     Equivalents: PARI/GP `_.clgp`. *)
  val m_clgp : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_codiff ctx x` extracts PARI/GP member `_.codiff` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.codiff)`.

     Equivalents: PARI/GP `_.codiff`. *)
  val m_codiff : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_cyc ctx x` extracts PARI/GP member `_.cyc` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.cyc)`.

     Equivalents: PARI/GP `_.cyc`. *)
  val m_cyc : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_diff ctx x` extracts PARI/GP member `_.diff` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.diff)`.

     Equivalents: PARI/GP `_.diff`. *)
  val m_diff : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_disc ctx x` extracts PARI/GP member `_.disc` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.disc)`.

     Equivalents: PARI/GP `_.disc`. *)
  val m_disc : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_e ctx x` extracts PARI/GP member `_.e` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.e)`.

     Equivalents: PARI/GP `_.e`. *)
  val m_e : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_eta ctx x` extracts PARI/GP member `_.eta` from `x` via `lib/math/curve` `Ell accessor (.eta)`.

     Equivalents: PARI/GP `_.eta`. *)
  val m_eta : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_f ctx x` extracts PARI/GP member `_.f` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.f)`.

     Equivalents: PARI/GP `_.f`. *)
  val m_f : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_fu ctx x` extracts PARI/GP member `_.fu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.fu)`.

     Equivalents: PARI/GP `_.fu`. *)
  val m_fu : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_gen ctx x` extracts PARI/GP member `_.gen` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.gen)`.

     Equivalents: PARI/GP `_.gen`. *)
  val m_gen : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_group ctx x` extracts PARI/GP member `_.group` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.group)`.

     Equivalents: PARI/GP `_.group`. *)
  val m_group : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_index ctx x` extracts PARI/GP member `_.index` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.index)`.

     Equivalents: PARI/GP `_.index`. *)
  val m_index : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_j ctx x` extracts PARI/GP member `_.j` from `x` via `lib/math/curve` `Ell accessor (.j)`.

     Equivalents: PARI/GP `_.j`. *)
  val m_j : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_mod ctx x` extracts PARI/GP member `_.mod` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.mod)`.

     Equivalents: PARI/GP `_.mod`. *)
  val m_mod : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_nf ctx x` extracts PARI/GP member `_.nf` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.nf)`.

     Equivalents: PARI/GP `_.nf`. *)
  val m_nf : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_no ctx x` extracts PARI/GP member `_.no` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.no)`.

     Equivalents: PARI/GP `_.no`. *)
  val m_no : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_normfu ctx x` extracts PARI/GP member `_.normfu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.normfu)`.

     Equivalents: PARI/GP `_.normfu`. *)
  val m_normfu : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_omega ctx x` extracts PARI/GP member `_.omega` from `x` via `lib/math/curve` `Ell accessor (.omega)`.

     Equivalents: PARI/GP `_.omega`. *)
  val m_omega : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_orders ctx x` extracts PARI/GP member `_.orders` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.orders)`.

     Equivalents: PARI/GP `_.orders`. *)
  val m_orders : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_p ctx x` extracts PARI/GP member `_.p` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.p)`.

     Equivalents: PARI/GP `_.p`. *)
  val m_p : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_pol ctx x` extracts PARI/GP member `_.pol` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.pol)`.

     Equivalents: PARI/GP `_.pol`. *)
  val m_pol : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_polabs ctx x` extracts PARI/GP member `_.polabs` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.polabs)`.

     Equivalents: PARI/GP `_.polabs`. *)
  val m_polabs : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_r1 ctx x` extracts PARI/GP member `_.r1` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.r1)`.

     Equivalents: PARI/GP `_.r1`. *)
  val m_r1 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_r2 ctx x` extracts PARI/GP member `_.r2` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.r2)`.

     Equivalents: PARI/GP `_.r2`. *)
  val m_r2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_reg ctx x` extracts PARI/GP member `_.reg` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.reg)`.

     Equivalents: PARI/GP `_.reg`. *)
  val m_reg : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_roots ctx x` extracts PARI/GP member `_.roots` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.roots)`.

     Equivalents: PARI/GP `_.roots`. *)
  val m_roots : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_sign ctx x` extracts PARI/GP member `_.sign` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.sign)`.

     Equivalents: PARI/GP `_.sign`. *)
  val m_sign : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_t2 ctx x` extracts PARI/GP member `_.t2` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.t2)`.

     Equivalents: PARI/GP `_.t2`. *)
  val m_t2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_tate ctx x` extracts PARI/GP member `_.tate` from `x` via `lib/math/curve` `Ell accessor (.tate)`.

     Equivalents: PARI/GP `_.tate`. *)
  val m_tate : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_tu ctx x` extracts PARI/GP member `_.tu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.tu)`.

     Equivalents: PARI/GP `_.tu`. *)
  val m_tu : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_zk ctx x` extracts PARI/GP member `_.zk` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.zk)`.

     Equivalents: PARI/GP `_.zk`. *)
  val m_zk : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_zkst ctx x` extracts PARI/GP member `_.zkst` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.zkst)`.

     Equivalents: PARI/GP `_.zkst`. *)
  val m_zkst : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* ---- Modular forms (69 functions) ---- *)

  (* `lfunmf ctx args` invokes PARI/GP `lfunmf` via `lib/math/modform` `ModForm (lfunmf)`.

     Equivalents: PARI/GP `lfunmf`. *)
  val lfunmf : PariGen.ctx -> args -> PariGen.gen

  (* `mfDelta ctx args` invokes PARI/GP `mfDelta` via `lib/math/modform` `ModForm (mfDelta)`.

     Equivalents: PARI/GP `mfDelta`. *)
  val mfDelta : PariGen.ctx -> args -> PariGen.gen

  (* `mfEH ctx args` invokes PARI/GP `mfEH` via `lib/math/modform` `ModForm (mfEH)`.

     Equivalents: PARI/GP `mfEH`. *)
  val mfEH : PariGen.ctx -> args -> PariGen.gen

  (* `mfEk ctx args` invokes PARI/GP `mfEk` via `lib/math/modform` `ModForm (mfEk)`.

     Equivalents: PARI/GP `mfEk`. *)
  val mfEk : PariGen.ctx -> args -> PariGen.gen

  (* `mfTheta ctx args` invokes PARI/GP `mfTheta` via `lib/math/modform` `ModForm (mfTheta)`.

     Equivalents: PARI/GP `mfTheta`. *)
  val mfTheta : PariGen.ctx -> args -> PariGen.gen

  (* `mfatkin ctx args` invokes PARI/GP `mfatkin` via `lib/math/modform` `ModForm (mfatkin)`.

     Equivalents: PARI/GP `mfatkin`. *)
  val mfatkin : PariGen.ctx -> args -> PariGen.gen

  (* `mfatkineigenvalues ctx args` invokes PARI/GP `mfatkineigenvalues` via `lib/math/modform` `ModForm (mfatkineigenvalues)`.

     Equivalents: PARI/GP `mfatkineigenvalues`. *)
  val mfatkineigenvalues : PariGen.ctx -> args -> PariGen.gen

  (* `mfatkininit ctx args` invokes PARI/GP `mfatkininit` via `lib/math/modform` `ModForm (mfatkininit)`.

     Equivalents: PARI/GP `mfatkininit`. *)
  val mfatkininit : PariGen.ctx -> args -> PariGen.gen

  (* `mfbasis ctx args` invokes PARI/GP `mfbasis` via `lib/math/modform` `ModForm (mfbasis)`.

     Equivalents: PARI/GP `mfbasis`. *)
  val mfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfbd ctx args` invokes PARI/GP `mfbd` via `lib/math/modform` `ModForm (mfbd)`.

     Equivalents: PARI/GP `mfbd`. *)
  val mfbd : PariGen.ctx -> args -> PariGen.gen

  (* `mfbracket ctx args` invokes PARI/GP `mfbracket` via `lib/math/modform` `ModForm (mfbracket)`.

     Equivalents: PARI/GP `mfbracket`. *)
  val mfbracket : PariGen.ctx -> args -> PariGen.gen

  (* `mfcoef ctx args` invokes PARI/GP `mfcoef` via `lib/math/modform` `ModForm (mfcoef)`.

     Equivalents: PARI/GP `mfcoef`. *)
  val mfcoef : PariGen.ctx -> args -> PariGen.gen

  (* `mfcoefs ctx args` invokes PARI/GP `mfcoefs` via `lib/math/modform` `ModForm (mfcoefs)`.

     Equivalents: PARI/GP `mfcoefs`. *)
  val mfcoefs : PariGen.ctx -> args -> PariGen.gen

  (* `mfconductor ctx args` invokes PARI/GP `mfconductor` via `lib/math/modform` `ModForm (mfconductor)`.

     Equivalents: PARI/GP `mfconductor`. *)
  val mfconductor : PariGen.ctx -> args -> PariGen.gen

  (* `mfcosets ctx args` invokes PARI/GP `mfcosets` via `lib/math/modform` `ModForm (mfcosets)`.

     Equivalents: PARI/GP `mfcosets`. *)
  val mfcosets : PariGen.ctx -> args -> PariGen.gen

  (* `mfcuspisregular ctx args` invokes PARI/GP `mfcuspisregular` via `lib/math/modform` `ModForm (mfcuspisregular)`.

     Equivalents: PARI/GP `mfcuspisregular`. *)
  val mfcuspisregular : PariGen.ctx -> args -> PariGen.gen

  (* `mfcusps ctx args` invokes PARI/GP `mfcusps` via `lib/math/modform` `ModForm (mfcusps)`.

     Equivalents: PARI/GP `mfcusps`. *)
  val mfcusps : PariGen.ctx -> args -> PariGen.gen

  (* `mfcuspval ctx args` invokes PARI/GP `mfcuspval` via `lib/math/modform` `ModForm (mfcuspval)`.

     Equivalents: PARI/GP `mfcuspval`. *)
  val mfcuspval : PariGen.ctx -> args -> PariGen.gen

  (* `mfcuspwidth ctx args` invokes PARI/GP `mfcuspwidth` via `lib/math/modform` `ModForm (mfcuspwidth)`.

     Equivalents: PARI/GP `mfcuspwidth`. *)
  val mfcuspwidth : PariGen.ctx -> args -> PariGen.gen

  (* `mfderiv ctx args` invokes PARI/GP `mfderiv` via `lib/math/modform` `ModForm (mfderiv)`.

     Equivalents: PARI/GP `mfderiv`. *)
  val mfderiv : PariGen.ctx -> args -> PariGen.gen

  (* `mfderivE2 ctx args` invokes PARI/GP `mfderivE2` via `lib/math/modform` `ModForm (mfderivE2)`.

     Equivalents: PARI/GP `mfderivE2`. *)
  val mfderivE2 : PariGen.ctx -> args -> PariGen.gen

  (* `mfdescribe ctx args` invokes PARI/GP `mfdescribe` via `lib/math/modform` `ModForm (mfdescribe)`.

     Equivalents: PARI/GP `mfdescribe`. *)
  val mfdescribe : PariGen.ctx -> args -> PariGen.gen

  (* `mfdim ctx args` invokes PARI/GP `mfdim` via `lib/math/modform` `ModForm (mfdim)`.

     Equivalents: PARI/GP `mfdim`. *)
  val mfdim : PariGen.ctx -> args -> PariGen.gen

  (* `mfdiv ctx args` invokes PARI/GP `mfdiv` via `lib/math/modform` `ModForm (mfdiv)`.

     Equivalents: PARI/GP `mfdiv`. *)
  val mfdiv : PariGen.ctx -> args -> PariGen.gen

  (* `mfeigenbasis ctx args` invokes PARI/GP `mfeigenbasis` via `lib/math/modform` `ModForm (mfeigenbasis)`.

     Equivalents: PARI/GP `mfeigenbasis`. *)
  val mfeigenbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfeigensearch ctx args` invokes PARI/GP `mfeigensearch` via `lib/math/modform` `ModForm (mfeigensearch)`.

     Equivalents: PARI/GP `mfeigensearch`. *)
  val mfeigensearch : PariGen.ctx -> args -> PariGen.gen

  (* `mfeisenstein ctx args` invokes PARI/GP `mfeisenstein` via `lib/math/modform` `ModForm (mfeisenstein)`.

     Equivalents: PARI/GP `mfeisenstein`. *)
  val mfeisenstein : PariGen.ctx -> args -> PariGen.gen

  (* `mfembed ctx args` invokes PARI/GP `mfembed` via `lib/math/modform` `ModForm (mfembed)`.

     Equivalents: PARI/GP `mfembed`. *)
  val mfembed : PariGen.ctx -> args -> PariGen.gen

  (* `mfeval ctx args` invokes PARI/GP `mfeval` via `lib/math/modform` `ModForm (mfeval)`.

     Equivalents: PARI/GP `mfeval`. *)
  val mfeval : PariGen.ctx -> args -> PariGen.gen

  (* `mffields ctx args` invokes PARI/GP `mffields` via `lib/math/modform` `ModForm (mffields)`.

     Equivalents: PARI/GP `mffields`. *)
  val mffields : PariGen.ctx -> args -> PariGen.gen

  (* `mffromell ctx args` invokes PARI/GP `mffromell` via `lib/math/modform` `ModForm (mffromell)`.

     Equivalents: PARI/GP `mffromell`. *)
  val mffromell : PariGen.ctx -> args -> PariGen.gen

  (* `mffrometaquo ctx args` invokes PARI/GP `mffrometaquo` via `lib/math/modform` `ModForm (mffrometaquo)`.

     Equivalents: PARI/GP `mffrometaquo`. *)
  val mffrometaquo : PariGen.ctx -> args -> PariGen.gen

  (* `mffromlfun ctx args` invokes PARI/GP `mffromlfun` via `lib/math/lfun` `LFun` (`mfFromLfun`).

     Equivalents: PARI/GP `mffromlfun`. *)
  val mffromlfun : PariGen.ctx -> args -> PariGen.gen

  (* `mffromqf ctx args` invokes PARI/GP `mffromqf` via `lib/math/modform` `ModForm (mffromqf)`.

     Equivalents: PARI/GP `mffromqf`. *)
  val mffromqf : PariGen.ctx -> args -> PariGen.gen

  (* `mfgaloisprojrep ctx args` invokes PARI/GP `mfgaloisprojrep` via `lib/math/modform` `ModForm (mfgaloisprojrep)`.

     Equivalents: PARI/GP `mfgaloisprojrep`. *)
  val mfgaloisprojrep : PariGen.ctx -> args -> PariGen.gen

  (* `mfgaloistype ctx args` invokes PARI/GP `mfgaloistype` via `lib/math/modform` `ModForm (mfgaloistype)`.

     Equivalents: PARI/GP `mfgaloistype`. *)
  val mfgaloistype : PariGen.ctx -> args -> PariGen.gen

  (* `mfhecke ctx args` invokes PARI/GP `mfhecke` via `lib/math/modform` `ModForm (mfhecke)`.

     Equivalents: PARI/GP `mfhecke`. *)
  val mfhecke : PariGen.ctx -> args -> PariGen.gen

  (* `mfheckemat ctx args` invokes PARI/GP `mfheckemat` via `lib/math/modform` `ModForm (mfheckemat)`.

     Equivalents: PARI/GP `mfheckemat`. *)
  val mfheckemat : PariGen.ctx -> args -> PariGen.gen

  (* `mfinit ctx args` invokes PARI/GP `mfinit` via `lib/math/modform` `ModForm (mfinit)`.

     Equivalents: PARI/GP `mfinit`. *)
  val mfinit : PariGen.ctx -> args -> PariGen.gen

  (* `mfisCM ctx args` invokes PARI/GP `mfisCM` via `lib/math/modform` `ModForm (mfisCM)`.

     Equivalents: PARI/GP `mfisCM`. *)
  val mfisCM : PariGen.ctx -> args -> PariGen.gen

  (* `mfisequal ctx args` invokes PARI/GP `mfisequal` via `lib/math/modform` `ModForm (mfisequal)`.

     Equivalents: PARI/GP `mfisequal`. *)
  val mfisequal : PariGen.ctx -> args -> PariGen.gen

  (* `mfisetaquo ctx args` invokes PARI/GP `mfisetaquo` via `lib/math/modform` `ModForm (mfisetaquo)`.

     Equivalents: PARI/GP `mfisetaquo`. *)
  val mfisetaquo : PariGen.ctx -> args -> PariGen.gen

  (* `mfkohnenbasis ctx args` invokes PARI/GP `mfkohnenbasis` via `lib/math/modform` `ModForm (mfkohnenbasis)`.

     Equivalents: PARI/GP `mfkohnenbasis`. *)
  val mfkohnenbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfkohnenbijection ctx args` invokes PARI/GP `mfkohnenbijection` via `lib/math/modform` `ModForm (mfkohnenbijection)`.

     Equivalents: PARI/GP `mfkohnenbijection`. *)
  val mfkohnenbijection : PariGen.ctx -> args -> PariGen.gen

  (* `mfkohneneigenbasis ctx args` invokes PARI/GP `mfkohneneigenbasis` via `lib/math/modform` `ModForm (mfkohneneigenbasis)`.

     Equivalents: PARI/GP `mfkohneneigenbasis`. *)
  val mfkohneneigenbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mflinear ctx args` invokes PARI/GP `mflinear` via `lib/math/modform` `ModForm (mflinear)`.

     Equivalents: PARI/GP `mflinear`. *)
  val mflinear : PariGen.ctx -> args -> PariGen.gen

  (* `mfmanin ctx args` invokes PARI/GP `mfmanin` via `lib/math/modform` `ModForm (mfmanin)`.

     Equivalents: PARI/GP `mfmanin`. *)
  val mfmanin : PariGen.ctx -> args -> PariGen.gen

  (* `mfmul ctx args` invokes PARI/GP `mfmul` via `lib/math/modform` `ModForm (mfmul)`.

     Equivalents: PARI/GP `mfmul`. *)
  val mfmul : PariGen.ctx -> args -> PariGen.gen

  (* `mfnumcusps ctx args` invokes PARI/GP `mfnumcusps` via `lib/math/modform` `ModForm (mfnumcusps)`.

     Equivalents: PARI/GP `mfnumcusps`. *)
  val mfnumcusps : PariGen.ctx -> args -> PariGen.gen

  (* `mfparams ctx args` invokes PARI/GP `mfparams` via `lib/math/modform` `ModForm (mfparams)`.

     Equivalents: PARI/GP `mfparams`. *)
  val mfparams : PariGen.ctx -> args -> PariGen.gen

  (* `mfperiodpol ctx args` invokes PARI/GP `mfperiodpol` via `lib/math/modform` `ModForm (mfperiodpol)`.

     Equivalents: PARI/GP `mfperiodpol`. *)
  val mfperiodpol : PariGen.ctx -> args -> PariGen.gen

  (* `mfperiodpolbasis ctx args` invokes PARI/GP `mfperiodpolbasis` via `lib/math/modform` `ModForm (mfperiodpolbasis)`.

     Equivalents: PARI/GP `mfperiodpolbasis`. *)
  val mfperiodpolbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfpetersson ctx args` invokes PARI/GP `mfpetersson` via `lib/math/modform` `ModForm (mfpetersson)`.

     Equivalents: PARI/GP `mfpetersson`. *)
  val mfpetersson : PariGen.ctx -> args -> PariGen.gen

  (* `mfpow ctx args` invokes PARI/GP `mfpow` via `lib/math/modform` `ModForm (mfpow)`.

     Equivalents: PARI/GP `mfpow`. *)
  val mfpow : PariGen.ctx -> args -> PariGen.gen

  (* `mfsearch ctx args` invokes PARI/GP `mfsearch` via `lib/math/modform` `ModForm (mfsearch)`.

     Equivalents: PARI/GP `mfsearch`. *)
  val mfsearch : PariGen.ctx -> args -> PariGen.gen

  (* `mfshift ctx args` invokes PARI/GP `mfshift` via `lib/math/modform` `ModForm (mfshift)`.

     Equivalents: PARI/GP `mfshift`. *)
  val mfshift : PariGen.ctx -> args -> PariGen.gen

  (* `mfshimura ctx args` invokes PARI/GP `mfshimura` via `lib/math/modform` `ModForm (mfshimura)`.

     Equivalents: PARI/GP `mfshimura`. *)
  val mfshimura : PariGen.ctx -> args -> PariGen.gen

  (* `mfslashexpansion ctx args` invokes PARI/GP `mfslashexpansion` via `lib/math/modform` `ModForm (mfslashexpansion)`.

     Equivalents: PARI/GP `mfslashexpansion`. *)
  val mfslashexpansion : PariGen.ctx -> args -> PariGen.gen

  (* `mfspace ctx args` invokes PARI/GP `mfspace` via `lib/math/modform` `ModForm (mfspace)`.

     Equivalents: PARI/GP `mfspace`. *)
  val mfspace : PariGen.ctx -> args -> PariGen.gen

  (* `mfsplit ctx args` invokes PARI/GP `mfsplit` via `lib/math/modform` `ModForm (mfsplit)`.

     Equivalents: PARI/GP `mfsplit`. *)
  val mfsplit : PariGen.ctx -> args -> PariGen.gen

  (* `mfsturm ctx args` invokes PARI/GP `mfsturm` via `lib/math/modform` `ModForm (mfsturm)`.

     Equivalents: PARI/GP `mfsturm`. *)
  val mfsturm : PariGen.ctx -> args -> PariGen.gen

  (* `mfsymbol ctx args` invokes PARI/GP `mfsymbol` via `lib/math/modform` `ModForm (mfsymbol)`.

     Equivalents: PARI/GP `mfsymbol`. *)
  val mfsymbol : PariGen.ctx -> args -> PariGen.gen

  (* `mfsymboleval ctx args` invokes PARI/GP `mfsymboleval` via `lib/math/modform` `ModForm (mfsymboleval)`.

     Equivalents: PARI/GP `mfsymboleval`. *)
  val mfsymboleval : PariGen.ctx -> args -> PariGen.gen

  (* `mftaylor ctx args` invokes PARI/GP `mftaylor` via `lib/math/modform` `ModForm (mftaylor)`.

     Equivalents: PARI/GP `mftaylor`. *)
  val mftaylor : PariGen.ctx -> args -> PariGen.gen

  (* `mftobasis ctx args` invokes PARI/GP `mftobasis` via `lib/math/modform` `ModForm (mftobasis)`.

     Equivalents: PARI/GP `mftobasis`. *)
  val mftobasis : PariGen.ctx -> args -> PariGen.gen

  (* `mftocoset ctx args` invokes PARI/GP `mftocoset` via `lib/math/modform` `ModForm (mftocoset)`.

     Equivalents: PARI/GP `mftocoset`. *)
  val mftocoset : PariGen.ctx -> args -> PariGen.gen

  (* `mftonew ctx args` invokes PARI/GP `mftonew` via `lib/math/modform` `ModForm (mftonew)`.

     Equivalents: PARI/GP `mftonew`. *)
  val mftonew : PariGen.ctx -> args -> PariGen.gen

  (* `mftraceform ctx args` invokes PARI/GP `mftraceform` via `lib/math/modform` `ModForm (mftraceform)`.

     Equivalents: PARI/GP `mftraceform`. *)
  val mftraceform : PariGen.ctx -> args -> PariGen.gen

  (* `mftwist ctx args` invokes PARI/GP `mftwist` via `lib/math/modform` `ModForm (mftwist)`.

     Equivalents: PARI/GP `mftwist`. *)
  val mftwist : PariGen.ctx -> args -> PariGen.gen

  (* ---- Modular symbols (31 functions) ---- *)

  (* `msatkinlehner ctx args` invokes PARI/GP `msatkinlehner` via `lib/math/modform` `ModSym (msatkinlehner)`.

     Equivalents: PARI/GP `msatkinlehner`. *)
  val msatkinlehner : PariGen.ctx -> args -> PariGen.gen

  (* `mscosets ctx args` invokes PARI/GP `mscosets` via `lib/math/modform` `ModSym (mscosets)`.

     Equivalents: PARI/GP `mscosets`. *)
  val mscosets : PariGen.ctx -> args -> PariGen.gen

  (* `mscuspidal ctx args` invokes PARI/GP `mscuspidal` via `lib/math/modform` `ModSym (mscuspidal)`.

     Equivalents: PARI/GP `mscuspidal`. *)
  val mscuspidal : PariGen.ctx -> args -> PariGen.gen

  (* `msdim ctx args` invokes PARI/GP `msdim` via `lib/math/modform` `ModSym (msdim)`.

     Equivalents: PARI/GP `msdim`. *)
  val msdim : PariGen.ctx -> args -> PariGen.gen

  (* `mseisenstein ctx args` invokes PARI/GP `mseisenstein` via `lib/math/modform` `ModSym (mseisenstein)`.

     Equivalents: PARI/GP `mseisenstein`. *)
  val mseisenstein : PariGen.ctx -> args -> PariGen.gen

  (* `mseval ctx args` invokes PARI/GP `mseval` via `lib/math/modform` `ModSym (mseval)`.

     Equivalents: PARI/GP `mseval`. *)
  val mseval : PariGen.ctx -> args -> PariGen.gen

  (* `msfarey ctx args` invokes PARI/GP `msfarey` via `lib/math/modform` `ModSym (msfarey)`.

     Equivalents: PARI/GP `msfarey`. *)
  val msfarey : PariGen.ctx -> args -> PariGen.gen

  (* `msfromcusp ctx args` invokes PARI/GP `msfromcusp` via `lib/math/modform` `ModSym (msfromcusp)`.

     Equivalents: PARI/GP `msfromcusp`. *)
  val msfromcusp : PariGen.ctx -> args -> PariGen.gen

  (* `msfromell ctx args` invokes PARI/GP `msfromell` via `lib/math/modform` `ModSym (msfromell)`.

     Equivalents: PARI/GP `msfromell`. *)
  val msfromell : PariGen.ctx -> args -> PariGen.gen

  (* `msfromhecke ctx args` invokes PARI/GP `msfromhecke` via `lib/math/modform` `ModSym (msfromhecke)`.

     Equivalents: PARI/GP `msfromhecke`. *)
  val msfromhecke : PariGen.ctx -> args -> PariGen.gen

  (* `msgetlevel ctx args` invokes PARI/GP `msgetlevel` via `lib/math/modform` `ModSym (msgetlevel)`.

     Equivalents: PARI/GP `msgetlevel`. *)
  val msgetlevel : PariGen.ctx -> args -> PariGen.gen

  (* `msgetsign ctx args` invokes PARI/GP `msgetsign` via `lib/math/modform` `ModSym (msgetsign)`.

     Equivalents: PARI/GP `msgetsign`. *)
  val msgetsign : PariGen.ctx -> args -> PariGen.gen

  (* `msgetweight ctx args` invokes PARI/GP `msgetweight` via `lib/math/modform` `ModSym (msgetweight)`.

     Equivalents: PARI/GP `msgetweight`. *)
  val msgetweight : PariGen.ctx -> args -> PariGen.gen

  (* `mshecke ctx args` invokes PARI/GP `mshecke` via `lib/math/modform` `ModSym (mshecke)`.

     Equivalents: PARI/GP `mshecke`. *)
  val mshecke : PariGen.ctx -> args -> PariGen.gen

  (* `msinit ctx args` invokes PARI/GP `msinit` via `lib/math/modform` `ModSym (msinit)`.

     Equivalents: PARI/GP `msinit`. *)
  val msinit : PariGen.ctx -> args -> PariGen.gen

  (* `msissymbol ctx args` invokes PARI/GP `msissymbol` via `lib/math/modform` `ModSym (msissymbol)`.

     Equivalents: PARI/GP `msissymbol`. *)
  val msissymbol : PariGen.ctx -> args -> PariGen.gen

  (* `mslattice ctx args` invokes PARI/GP `mslattice` via `lib/math/modform` `ModSym (mslattice)`.

     Equivalents: PARI/GP `mslattice`. *)
  val mslattice : PariGen.ctx -> args -> PariGen.gen

  (* `msnew ctx args` invokes PARI/GP `msnew` via `lib/math/modform` `ModSym (msnew)`.

     Equivalents: PARI/GP `msnew`. *)
  val msnew : PariGen.ctx -> args -> PariGen.gen

  (* `msomseval ctx args` invokes PARI/GP `msomseval` via `lib/math/modform` `ModSym (msomseval)`.

     Equivalents: PARI/GP `msomseval`. *)
  val msomseval : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicL ctx args` invokes PARI/GP `mspadicL` via `lib/math/modform` `ModSym (mspadicL)`.

     Equivalents: PARI/GP `mspadicL`. *)
  val mspadicL : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicinit ctx args` invokes PARI/GP `mspadicinit` via `lib/math/modform` `ModSym (mspadicinit)`.

     Equivalents: PARI/GP `mspadicinit`. *)
  val mspadicinit : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicmoments ctx args` invokes PARI/GP `mspadicmoments` via `lib/math/modform` `ModSym (mspadicmoments)`.

     Equivalents: PARI/GP `mspadicmoments`. *)
  val mspadicmoments : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicseries ctx args` invokes PARI/GP `mspadicseries` via `lib/math/modform` `ModSym (mspadicseries)`.

     Equivalents: PARI/GP `mspadicseries`. *)
  val mspadicseries : PariGen.ctx -> args -> PariGen.gen

  (* `mspathgens ctx args` invokes PARI/GP `mspathgens` via `lib/math/modform` `ModSym (mspathgens)`.

     Equivalents: PARI/GP `mspathgens`. *)
  val mspathgens : PariGen.ctx -> args -> PariGen.gen

  (* `mspathlog ctx args` invokes PARI/GP `mspathlog` via `lib/math/modform` `ModSym (mspathlog)`.

     Equivalents: PARI/GP `mspathlog`. *)
  val mspathlog : PariGen.ctx -> args -> PariGen.gen

  (* `mspetersson ctx args` invokes PARI/GP `mspetersson` via `lib/math/modform` `ModSym (mspetersson)`.

     Equivalents: PARI/GP `mspetersson`. *)
  val mspetersson : PariGen.ctx -> args -> PariGen.gen

  (* `mspolygon ctx args` invokes PARI/GP `mspolygon` via `lib/math/modform` `ModSym (mspolygon)`.

     Equivalents: PARI/GP `mspolygon`. *)
  val mspolygon : PariGen.ctx -> args -> PariGen.gen

  (* `msqexpansion ctx args` invokes PARI/GP `msqexpansion` via `lib/math/modform` `ModSym (msqexpansion)`.

     Equivalents: PARI/GP `msqexpansion`. *)
  val msqexpansion : PariGen.ctx -> args -> PariGen.gen

  (* `mssplit ctx args` invokes PARI/GP `mssplit` via `lib/math/modform` `ModSym (mssplit)`.

     Equivalents: PARI/GP `mssplit`. *)
  val mssplit : PariGen.ctx -> args -> PariGen.gen

  (* `msstar ctx args` invokes PARI/GP `msstar` via `lib/math/modform` `ModSym (msstar)`.

     Equivalents: PARI/GP `msstar`. *)
  val msstar : PariGen.ctx -> args -> PariGen.gen

  (* `mstooms ctx args` invokes PARI/GP `mstooms` via `lib/math/modform` `ModSym (mstooms)`.

     Equivalents: PARI/GP `mstooms`. *)
  val mstooms : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number fields (112 functions) ---- *)

  (* `bnfcertify ctx args` invokes PARI/GP `bnfcertify` via `lib/math/nf` `Bnf (bnfcertify)`.

     Equivalents: PARI/GP `bnfcertify`. *)
  val bnfcertify : PariGen.ctx -> args -> PariGen.gen

  (* `bnfdecodemodule ctx args` invokes PARI/GP `bnfdecodemodule` via `lib/math/nf` `Bnf (bnfdecodemodule)`.

     Equivalents: PARI/GP `bnfdecodemodule`. *)
  val bnfdecodemodule : PariGen.ctx -> args -> PariGen.gen

  (* `bnfinit ctx args` invokes PARI/GP `bnfinit` via `lib/math/nf` `Bnf (bnfinit)`.

     Equivalents: PARI/GP `bnfinit`. *)
  val bnfinit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisintnorm ctx args` invokes PARI/GP `bnfisintnorm` via `lib/math/nf` `Bnf (bnfisintnorm)`.

     Equivalents: PARI/GP `bnfisintnorm`. *)
  val bnfisintnorm : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisnorm ctx args` invokes PARI/GP `bnfisnorm` via `lib/math/nf` `Bnf (bnfisnorm)`.

     Equivalents: PARI/GP `bnfisnorm`. *)
  val bnfisnorm : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisprincipal ctx args` invokes PARI/GP `bnfisprincipal` via `lib/math/nf` `Bnf (bnfisprincipal)`.

     Equivalents: PARI/GP `bnfisprincipal`. *)
  val bnfisprincipal : PariGen.ctx -> args -> PariGen.gen

  (* `bnfissunit ctx args` invokes PARI/GP `bnfissunit` via `lib/math/nf` `Bnf (bnfissunit)`.

     Equivalents: PARI/GP `bnfissunit`. *)
  val bnfissunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisunit ctx args` invokes PARI/GP `bnfisunit` via `lib/math/nf` `Bnf (bnfisunit)`.

     Equivalents: PARI/GP `bnfisunit`. *)
  val bnfisunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnflog ctx args` invokes PARI/GP `bnflog` via `lib/math/nf` `Bnf (bnflog)`.

     Equivalents: PARI/GP `bnflog`. *)
  val bnflog : PariGen.ctx -> args -> PariGen.gen

  (* `bnflogdegree ctx args` invokes PARI/GP `bnflogdegree` via `lib/math/nf` `Bnf (bnflogdegree)`.

     Equivalents: PARI/GP `bnflogdegree`. *)
  val bnflogdegree : PariGen.ctx -> args -> PariGen.gen

  (* `bnflogef ctx args` invokes PARI/GP `bnflogef` via `lib/math/nf` `Bnf (bnflogef)`.

     Equivalents: PARI/GP `bnflogef`. *)
  val bnflogef : PariGen.ctx -> args -> PariGen.gen

  (* `bnfnarrow ctx args` invokes PARI/GP `bnfnarrow` via `lib/math/nf` `Bnf (bnfnarrow)`.

     Equivalents: PARI/GP `bnfnarrow`. *)
  val bnfnarrow : PariGen.ctx -> args -> PariGen.gen

  (* `bnfsignunit ctx args` invokes PARI/GP `bnfsignunit` via `lib/math/nf` `Bnf (bnfsignunit)`.

     Equivalents: PARI/GP `bnfsignunit`. *)
  val bnfsignunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfsunit ctx args` invokes PARI/GP `bnfsunit` via `lib/math/nf` `Bnf (bnfsunit)`.

     Equivalents: PARI/GP `bnfsunit`. *)
  val bnfsunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfunits ctx args` invokes PARI/GP `bnfunits` via `lib/math/nf` `Bnf (bnfunits)`.

     Equivalents: PARI/GP `bnfunits`. *)
  val bnfunits : PariGen.ctx -> args -> PariGen.gen

  (* `dirzetak ctx args` invokes PARI/GP `dirzetak` via `lib/math/nf` `Bnf (dirzetak)`.

     Equivalents: PARI/GP `dirzetak`. *)
  val dirzetak : PariGen.ctx -> args -> PariGen.gen

  (* `factornf ctx args` invokes PARI/GP `factornf` via `lib/math/nf` `Nf (factornf)`.

     Equivalents: PARI/GP `factornf`. *)
  val factornf : PariGen.ctx -> args -> PariGen.gen

  (* `idealadd ctx args` invokes PARI/GP `idealadd` via `lib/math/nf` `Ideal (idealadd)`.

     Equivalents: PARI/GP `idealadd`. *)
  val idealadd : PariGen.ctx -> args -> PariGen.gen

  (* `idealaddtoone ctx args` invokes PARI/GP `idealaddtoone` via `lib/math/nf` `Ideal (idealaddtoone)`.

     Equivalents: PARI/GP `idealaddtoone`. *)
  val idealaddtoone : PariGen.ctx -> args -> PariGen.gen

  (* `idealappr ctx args` invokes PARI/GP `idealappr` via `lib/math/nf` `Ideal (idealappr)`.

     Equivalents: PARI/GP `idealappr`. *)
  val idealappr : PariGen.ctx -> args -> PariGen.gen

  (* `idealchinese ctx args` invokes PARI/GP `idealchinese` via `lib/math/nf` `Ideal (idealchinese)`.

     Equivalents: PARI/GP `idealchinese`. *)
  val idealchinese : PariGen.ctx -> args -> PariGen.gen

  (* `idealcoprime ctx args` invokes PARI/GP `idealcoprime` via `lib/math/nf` `Ideal (idealcoprime)`.

     Equivalents: PARI/GP `idealcoprime`. *)
  val idealcoprime : PariGen.ctx -> args -> PariGen.gen

  (* `idealdiv ctx args` invokes PARI/GP `idealdiv` via `lib/math/nf` `Ideal (idealdiv)`.

     Equivalents: PARI/GP `idealdiv`. *)
  val idealdiv : PariGen.ctx -> args -> PariGen.gen

  (* `idealdown ctx args` invokes PARI/GP `idealdown` via `lib/math/nf` `Ideal (idealdown)`.

     Equivalents: PARI/GP `idealdown`. *)
  val idealdown : PariGen.ctx -> args -> PariGen.gen

  (* `idealfactor ctx args` invokes PARI/GP `idealfactor` via `lib/math/nf` `Ideal (idealfactor)`.

     Equivalents: PARI/GP `idealfactor`. *)
  val idealfactor : PariGen.ctx -> args -> PariGen.gen

  (* `idealfactorback ctx args` invokes PARI/GP `idealfactorback` via `lib/math/nf` `Ideal (idealfactorback)`.

     Equivalents: PARI/GP `idealfactorback`. *)
  val idealfactorback : PariGen.ctx -> args -> PariGen.gen

  (* `idealfrobenius ctx args` invokes PARI/GP `idealfrobenius` via `lib/math/nf` `Ideal (idealfrobenius)`.

     Equivalents: PARI/GP `idealfrobenius`. *)
  val idealfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `idealfromgens ctx args` invokes PARI/GP `idealfromgens` via `lib/math/nf` `Ideal (idealfromgens)`.

     Equivalents: PARI/GP `idealfromgens`. *)
  val idealfromgens : PariGen.ctx -> args -> PariGen.gen

  (* `idealhnf ctx args` invokes PARI/GP `idealhnf` via `lib/math/nf` `Ideal (idealhnf)`.

     Equivalents: PARI/GP `idealhnf`. *)
  val idealhnf : PariGen.ctx -> args -> PariGen.gen

  (* `idealintersect ctx args` invokes PARI/GP `idealintersect` via `lib/math/nf` `Ideal (idealintersect)`.

     Equivalents: PARI/GP `idealintersect`. *)
  val idealintersect : PariGen.ctx -> args -> PariGen.gen

  (* `idealinv ctx args` invokes PARI/GP `idealinv` via `lib/math/nf` `Ideal (idealinv)`.

     Equivalents: PARI/GP `idealinv`. *)
  val idealinv : PariGen.ctx -> args -> PariGen.gen

  (* `idealismaximal ctx args` invokes PARI/GP `idealismaximal` via `lib/math/nf` `Ideal (idealismaximal)`.

     Equivalents: PARI/GP `idealismaximal`. *)
  val idealismaximal : PariGen.ctx -> args -> PariGen.gen

  (* `idealispower ctx args` invokes PARI/GP `idealispower` via `lib/math/nf` `Ideal (idealispower)`.

     Equivalents: PARI/GP `idealispower`. *)
  val idealispower : PariGen.ctx -> args -> PariGen.gen

  (* `ideallist ctx args` invokes PARI/GP `ideallist` via `lib/math/nf` `Ideal (ideallist)`.

     Equivalents: PARI/GP `ideallist`. *)
  val ideallist : PariGen.ctx -> args -> PariGen.gen

  (* `ideallistarch ctx args` invokes PARI/GP `ideallistarch` via `lib/math/nf` `Ideal (ideallistarch)`.

     Equivalents: PARI/GP `ideallistarch`. *)
  val ideallistarch : PariGen.ctx -> args -> PariGen.gen

  (* `ideallog ctx args` invokes PARI/GP `ideallog` via `lib/math/nf` `Ideal (ideallog)`.

     Equivalents: PARI/GP `ideallog`. *)
  val ideallog : PariGen.ctx -> args -> PariGen.gen

  (* `idealmin ctx args` invokes PARI/GP `idealmin` via `lib/math/nf` `Ideal (idealmin)`.

     Equivalents: PARI/GP `idealmin`. *)
  val idealmin : PariGen.ctx -> args -> PariGen.gen

  (* `idealmul ctx args` invokes PARI/GP `idealmul` via `lib/math/nf` `Ideal (idealmul)`.

     Equivalents: PARI/GP `idealmul`. *)
  val idealmul : PariGen.ctx -> args -> PariGen.gen

  (* `idealnorm ctx args` invokes PARI/GP `idealnorm` via `lib/math/nf` `Ideal (idealnorm)`.

     Equivalents: PARI/GP `idealnorm`. *)
  val idealnorm : PariGen.ctx -> args -> PariGen.gen

  (* `idealnumden ctx args` invokes PARI/GP `idealnumden` via `lib/math/nf` `Ideal (idealnumden)`.

     Equivalents: PARI/GP `idealnumden`. *)
  val idealnumden : PariGen.ctx -> args -> PariGen.gen

  (* `idealpow ctx args` invokes PARI/GP `idealpow` via `lib/math/nf` `Ideal (idealpow)`.

     Equivalents: PARI/GP `idealpow`. *)
  val idealpow : PariGen.ctx -> args -> PariGen.gen

  (* `idealprimedec ctx args` invokes PARI/GP `idealprimedec` via `lib/math/nf` `Ideal (idealprimedec)`.

     Equivalents: PARI/GP `idealprimedec`. *)
  val idealprimedec : PariGen.ctx -> args -> PariGen.gen

  (* `idealprincipalunits ctx args` invokes PARI/GP `idealprincipalunits` via `lib/math/nf` `Ideal (idealprincipalunits)`.

     Equivalents: PARI/GP `idealprincipalunits`. *)
  val idealprincipalunits : PariGen.ctx -> args -> PariGen.gen

  (* `idealramgroups ctx args` invokes PARI/GP `idealramgroups` via `lib/math/nf` `Ideal (idealramgroups)`.

     Equivalents: PARI/GP `idealramgroups`. *)
  val idealramgroups : PariGen.ctx -> args -> PariGen.gen

  (* `idealred ctx args` invokes PARI/GP `idealred` via `lib/math/nf` `Ideal (idealred)`.

     Equivalents: PARI/GP `idealred`. *)
  val idealred : PariGen.ctx -> args -> PariGen.gen

  (* `idealredmodpower ctx args` invokes PARI/GP `idealredmodpower` via `lib/math/nf` `Ideal (idealredmodpower)`.

     Equivalents: PARI/GP `idealredmodpower`. *)
  val idealredmodpower : PariGen.ctx -> args -> PariGen.gen

  (* `idealstar ctx args` invokes PARI/GP `idealstar` via `lib/math/nf` `Ideal (idealstar)`.

     Equivalents: PARI/GP `idealstar`. *)
  val idealstar : PariGen.ctx -> args -> PariGen.gen

  (* `idealtwoelt ctx args` invokes PARI/GP `idealtwoelt` via `lib/math/nf` `Ideal (idealtwoelt)`.

     Equivalents: PARI/GP `idealtwoelt`. *)
  val idealtwoelt : PariGen.ctx -> args -> PariGen.gen

  (* `idealval ctx args` invokes PARI/GP `idealval` via `lib/math/nf` `Ideal (idealval)`.

     Equivalents: PARI/GP `idealval`. *)
  val idealval : PariGen.ctx -> args -> PariGen.gen

  (* `matalgtobasis ctx args` invokes PARI/GP `matalgtobasis` via `lib/math/nf` `Nf (matalgtobasis)`.

     Equivalents: PARI/GP `matalgtobasis`. *)
  val matalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `matbasistoalg ctx args` invokes PARI/GP `matbasistoalg` via `lib/math/nf` `Nf (matbasistoalg)`.

     Equivalents: PARI/GP `matbasistoalg`. *)
  val matbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `modreverse ctx args` invokes PARI/GP `modreverse` via `lib/math/nf` `Nf (modreverse)`.

     Equivalents: PARI/GP `modreverse`. *)
  val modreverse : PariGen.ctx -> args -> PariGen.gen

  (* `newtonpoly ctx args` invokes PARI/GP `newtonpoly` via `lib/math/padic` `PadicPoly.newtonPoly`.

     Equivalents: PARI/GP `newtonpoly`. *)
  val newtonpoly : PariGen.ctx -> args -> PariGen.gen

  (* `nfalgtobasis ctx args` invokes PARI/GP `nfalgtobasis` via `lib/math/nf` `Nf (nfalgtobasis)`.

     Equivalents: PARI/GP `nfalgtobasis`. *)
  val nfalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `nfbasis ctx args` invokes PARI/GP `nfbasis` via `lib/math/nf` `Nf (nfbasis)`.

     Equivalents: PARI/GP `nfbasis`. *)
  val nfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `nfbasistoalg ctx args` invokes PARI/GP `nfbasistoalg` via `lib/math/nf` `Nf (nfbasistoalg)`.

     Equivalents: PARI/GP `nfbasistoalg`. *)
  val nfbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `nfcertify ctx args` invokes PARI/GP `nfcertify` via `lib/math/nf` `Nf (nfcertify)`.

     Equivalents: PARI/GP `nfcertify`. *)
  val nfcertify : PariGen.ctx -> args -> PariGen.gen

  (* `nfcompositum ctx args` invokes PARI/GP `nfcompositum` via `lib/math/nf` `Nf (nfcompositum)`.

     Equivalents: PARI/GP `nfcompositum`. *)
  val nfcompositum : PariGen.ctx -> args -> PariGen.gen

  (* `nfdisc ctx args` invokes PARI/GP `nfdisc` via `lib/math/nf` `Nf (nfdisc)`.

     Equivalents: PARI/GP `nfdisc`. *)
  val nfdisc : PariGen.ctx -> args -> PariGen.gen

  (* `nfdiscfactors ctx args` invokes PARI/GP `nfdiscfactors` via `lib/math/nf` `Nf (nfdiscfactors)`.

     Equivalents: PARI/GP `nfdiscfactors`. *)
  val nfdiscfactors : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltadd ctx args` invokes PARI/GP `nfeltadd` via `lib/math/nf` `Nf (nfeltadd)`.

     Equivalents: PARI/GP `nfeltadd`. *)
  val nfeltadd : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdiv ctx args` invokes PARI/GP `nfeltdiv` via `lib/math/nf` `Nf (nfeltdiv)`.

     Equivalents: PARI/GP `nfeltdiv`. *)
  val nfeltdiv : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdiveuc ctx args` invokes PARI/GP `nfeltdiveuc` via `lib/math/nf` `Nf (nfeltdiveuc)`.

     Equivalents: PARI/GP `nfeltdiveuc`. *)
  val nfeltdiveuc : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdivmodpr ctx args` invokes PARI/GP `nfeltdivmodpr` via `lib/math/nf` `Nf (nfeltdivmodpr)`.

     Equivalents: PARI/GP `nfeltdivmodpr`. *)
  val nfeltdivmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdivrem ctx args` invokes PARI/GP `nfeltdivrem` via `lib/math/nf` `Nf (nfeltdivrem)`.

     Equivalents: PARI/GP `nfeltdivrem`. *)
  val nfeltdivrem : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltembed ctx args` invokes PARI/GP `nfeltembed` via `lib/math/nf` `Nf (nfeltembed)`.

     Equivalents: PARI/GP `nfeltembed`. *)
  val nfeltembed : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltispower ctx args` invokes PARI/GP `nfeltispower` via `lib/math/nf` `Nf (nfeltispower)`.

     Equivalents: PARI/GP `nfeltispower`. *)
  val nfeltispower : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltissquare ctx args` invokes PARI/GP `nfeltissquare` via `lib/math/nf` `Nf (nfeltissquare)`.

     Equivalents: PARI/GP `nfeltissquare`. *)
  val nfeltissquare : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltmod ctx args` invokes PARI/GP `nfeltmod` via `lib/math/nf` `Nf (nfeltmod)`.

     Equivalents: PARI/GP `nfeltmod`. *)
  val nfeltmod : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltmul ctx args` invokes PARI/GP `nfeltmul` via `lib/math/nf` `Nf (nfeltmul)`.

     Equivalents: PARI/GP `nfeltmul`. *)
  val nfeltmul : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltmulmodpr ctx args` invokes PARI/GP `nfeltmulmodpr` via `lib/math/nf` `Nf (nfeltmulmodpr)`.

     Equivalents: PARI/GP `nfeltmulmodpr`. *)
  val nfeltmulmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltnorm ctx args` invokes PARI/GP `nfeltnorm` via `lib/math/nf` `Nf (nfeltnorm)`.

     Equivalents: PARI/GP `nfeltnorm`. *)
  val nfeltnorm : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltpow ctx args` invokes PARI/GP `nfeltpow` via `lib/math/nf` `Nf (nfeltpow)`.

     Equivalents: PARI/GP `nfeltpow`. *)
  val nfeltpow : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltpowmodpr ctx args` invokes PARI/GP `nfeltpowmodpr` via `lib/math/nf` `Nf (nfeltpowmodpr)`.

     Equivalents: PARI/GP `nfeltpowmodpr`. *)
  val nfeltpowmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltreduce ctx args` invokes PARI/GP `nfeltreduce` via `lib/math/nf` `Nf (nfeltreduce)`.

     Equivalents: PARI/GP `nfeltreduce`. *)
  val nfeltreduce : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltreducemodpr ctx args` invokes PARI/GP `nfeltreducemodpr` via `lib/math/nf` `Nf (nfeltreducemodpr)`.

     Equivalents: PARI/GP `nfeltreducemodpr`. *)
  val nfeltreducemodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltsign ctx args` invokes PARI/GP `nfeltsign` via `lib/math/nf` `Nf (nfeltsign)`.

     Equivalents: PARI/GP `nfeltsign`. *)
  val nfeltsign : PariGen.ctx -> args -> PariGen.gen

  (* `nfelttrace ctx args` invokes PARI/GP `nfelttrace` via `lib/math/nf` `Nf (nfelttrace)`.

     Equivalents: PARI/GP `nfelttrace`. *)
  val nfelttrace : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltval ctx args` invokes PARI/GP `nfeltval` via `lib/math/nf` `Nf (nfeltval)`.

     Equivalents: PARI/GP `nfeltval`. *)
  val nfeltval : PariGen.ctx -> args -> PariGen.gen

  (* `nffactor ctx args` invokes PARI/GP `nffactor` via `lib/math/nf` `Nf (nffactor)`.

     Equivalents: PARI/GP `nffactor`. *)
  val nffactor : PariGen.ctx -> args -> PariGen.gen

  (* `nffactorback ctx args` invokes PARI/GP `nffactorback` via `lib/math/nf` `Nf (nffactorback)`.

     Equivalents: PARI/GP `nffactorback`. *)
  val nffactorback : PariGen.ctx -> args -> PariGen.gen

  (* `nffactormod ctx args` invokes PARI/GP `nffactormod` via `lib/math/nf` `Nf (nffactormod)`.

     Equivalents: PARI/GP `nffactormod`. *)
  val nffactormod : PariGen.ctx -> args -> PariGen.gen

  (* `nfgaloisapply ctx args` invokes PARI/GP `nfgaloisapply` via `lib/math/nf` `Nf (nfgaloisapply)`.

     Equivalents: PARI/GP `nfgaloisapply`. *)
  val nfgaloisapply : PariGen.ctx -> args -> PariGen.gen

  (* `nfgaloisconj ctx args` invokes PARI/GP `nfgaloisconj` via `lib/math/nf` `Nf (nfgaloisconj)`.

     Equivalents: PARI/GP `nfgaloisconj`. *)
  val nfgaloisconj : PariGen.ctx -> args -> PariGen.gen

  (* `nfhilbert ctx args` invokes PARI/GP `nfhilbert` via `lib/math/nf` `Nf (nfhilbert)`.

     Equivalents: PARI/GP `nfhilbert`. *)
  val nfhilbert : PariGen.ctx -> args -> PariGen.gen

  (* `nfinit ctx args` invokes PARI/GP `nfinit` via `lib/math/nf` `Nf (nfinit)`.

     Equivalents: PARI/GP `nfinit`. *)
  val nfinit : PariGen.ctx -> args -> PariGen.gen

  (* `nfisideal ctx args` invokes PARI/GP `nfisideal` via `lib/math/nf` `Nf (nfisideal)`.

     Equivalents: PARI/GP `nfisideal`. *)
  val nfisideal : PariGen.ctx -> args -> PariGen.gen

  (* `nfisincl ctx args` invokes PARI/GP `nfisincl` via `lib/math/nf` `Nf (nfisincl)`.

     Equivalents: PARI/GP `nfisincl`. *)
  val nfisincl : PariGen.ctx -> args -> PariGen.gen

  (* `nfisisom ctx args` invokes PARI/GP `nfisisom` via `lib/math/nf` `Nf (nfisisom)`.

     Equivalents: PARI/GP `nfisisom`. *)
  val nfisisom : PariGen.ctx -> args -> PariGen.gen

  (* `nfislocalpower ctx args` invokes PARI/GP `nfislocalpower` via `lib/math/nf` `Nf (nfislocalpower)`.

     Equivalents: PARI/GP `nfislocalpower`. *)
  val nfislocalpower : PariGen.ctx -> args -> PariGen.gen

  (* `nfkermodpr ctx args` invokes PARI/GP `nfkermodpr` via `lib/math/nf` `Nf (nfkermodpr)`.

     Equivalents: PARI/GP `nfkermodpr`. *)
  val nfkermodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfmodpr ctx args` invokes PARI/GP `nfmodpr` via `lib/math/nf` `Nf (nfmodpr)`.

     Equivalents: PARI/GP `nfmodpr`. *)
  val nfmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfmodprinit ctx args` invokes PARI/GP `nfmodprinit` via `lib/math/nf` `Nf (nfmodprinit)`.

     Equivalents: PARI/GP `nfmodprinit`. *)
  val nfmodprinit : PariGen.ctx -> args -> PariGen.gen

  (* `nfmodprlift ctx args` invokes PARI/GP `nfmodprlift` via `lib/math/nf` `Nf (nfmodprlift)`.

     Equivalents: PARI/GP `nfmodprlift`. *)
  val nfmodprlift : PariGen.ctx -> args -> PariGen.gen

  (* `nfnewprec ctx args` invokes PARI/GP `nfnewprec` via `lib/math/nf` `Nf (nfnewprec)`.

     Equivalents: PARI/GP `nfnewprec`. *)
  val nfnewprec : PariGen.ctx -> args -> PariGen.gen

  (* `nfpolsturm ctx args` invokes PARI/GP `nfpolsturm` via `lib/math/nf` `Nf (nfpolsturm)`.

     Equivalents: PARI/GP `nfpolsturm`. *)
  val nfpolsturm : PariGen.ctx -> args -> PariGen.gen

  (* `nfroots ctx args` invokes PARI/GP `nfroots` via `lib/math/nf` `Nf (nfroots)`.

     Equivalents: PARI/GP `nfroots`. *)
  val nfroots : PariGen.ctx -> args -> PariGen.gen

  (* `nfrootsof1 ctx args` invokes PARI/GP `nfrootsof1` via `lib/math/nf` `Nf (nfrootsof1)`.

     Equivalents: PARI/GP `nfrootsof1`. *)
  val nfrootsof1 : PariGen.ctx -> args -> PariGen.gen

  (* `nfsolvemodpr ctx args` invokes PARI/GP `nfsolvemodpr` via `lib/math/nf` `Nf (nfsolvemodpr)`.

     Equivalents: PARI/GP `nfsolvemodpr`. *)
  val nfsolvemodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfsplitting ctx args` invokes PARI/GP `nfsplitting` via `lib/math/nf` `Nf (nfsplitting)`.

     Equivalents: PARI/GP `nfsplitting`. *)
  val nfsplitting : PariGen.ctx -> args -> PariGen.gen

  (* `nfsubfields ctx args` invokes PARI/GP `nfsubfields` via `lib/math/nf` `Nf (nfsubfields)`.

     Equivalents: PARI/GP `nfsubfields`. *)
  val nfsubfields : PariGen.ctx -> args -> PariGen.gen

  (* `nfsubfieldscm ctx args` invokes PARI/GP `nfsubfieldscm` via `lib/math/nf` `Nf (nfsubfieldscm)`.

     Equivalents: PARI/GP `nfsubfieldscm`. *)
  val nfsubfieldscm : PariGen.ctx -> args -> PariGen.gen

  (* `nfsubfieldsmax ctx args` invokes PARI/GP `nfsubfieldsmax` via `lib/math/nf` `Nf (nfsubfieldsmax)`.

     Equivalents: PARI/GP `nfsubfieldsmax`. *)
  val nfsubfieldsmax : PariGen.ctx -> args -> PariGen.gen

  (* `nfweilheight ctx args` invokes PARI/GP `nfweilheight` via `lib/math/nf` `Nf (nfweilheight)`.

     Equivalents: PARI/GP `nfweilheight`. *)
  val nfweilheight : PariGen.ctx -> args -> PariGen.gen

  (* `polcompositum ctx args` invokes PARI/GP `polcompositum` via `lib/math/nf` `Nf (polcompositum)`.

     Equivalents: PARI/GP `polcompositum`. *)
  val polcompositum : PariGen.ctx -> args -> PariGen.gen

  (* `polgalois ctx args` invokes PARI/GP `polgalois` via `lib/math/nf` `Galois` (`polGalois`).

     Equivalents: PARI/GP `polgalois`. *)
  val polgalois : PariGen.ctx -> args -> PariGen.gen

  (* `polred ctx args` invokes PARI/GP `polred` via `lib/math/nf` `Nf (polred)`.

     Equivalents: PARI/GP `polred`. *)
  val polred : PariGen.ctx -> args -> PariGen.gen

  (* `polredabs ctx args` invokes PARI/GP `polredabs` via `lib/math/nf` `Nf (polredabs)`.

     Equivalents: PARI/GP `polredabs`. *)
  val polredabs : PariGen.ctx -> args -> PariGen.gen

  (* `polredbest ctx args` invokes PARI/GP `polredbest` via `lib/math/nf` `Nf (polredbest)`.

     Equivalents: PARI/GP `polredbest`. *)
  val polredbest : PariGen.ctx -> args -> PariGen.gen

  (* `polredord ctx args` invokes PARI/GP `polredord` via `lib/math/nf` `Nf (polredord)`.

     Equivalents: PARI/GP `polredord`. *)
  val polredord : PariGen.ctx -> args -> PariGen.gen

  (* `poltschirnhaus ctx args` invokes PARI/GP `poltschirnhaus` via `lib/math/nf` `Nf (poltschirnhaus)`.

     Equivalents: PARI/GP `poltschirnhaus`. *)
  val poltschirnhaus : PariGen.ctx -> args -> PariGen.gen

  (* `subgrouplist ctx args` invokes PARI/GP `subgrouplist` via `lib/math/algebra` `AbelianGroup.subgroupList`.

     Equivalents: PARI/GP `subgrouplist`. *)
  val subgrouplist : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number fields galois (55 functions) ---- *)

  (* `bnrL1 ctx args` invokes PARI/GP `bnrL1` via `lib/math/nf` `Bnr (bnrL1)`.

     Equivalents: PARI/GP `bnrL1`. *)
  val bnrL1 : PariGen.ctx -> args -> PariGen.gen

  (* `bnrchar ctx args` invokes PARI/GP `bnrchar` via `lib/math/nf` `Bnr (bnrchar)`.

     Equivalents: PARI/GP `bnrchar`. *)
  val bnrchar : PariGen.ctx -> args -> PariGen.gen

  (* `bnrclassfield ctx args` invokes PARI/GP `bnrclassfield` via `lib/math/nf` `Bnr (bnrclassfield)`.

     Equivalents: PARI/GP `bnrclassfield`. *)
  val bnrclassfield : PariGen.ctx -> args -> PariGen.gen

  (* `bnrclassno ctx args` invokes PARI/GP `bnrclassno` via `lib/math/nf` `Bnr (bnrclassno)`.

     Equivalents: PARI/GP `bnrclassno`. *)
  val bnrclassno : PariGen.ctx -> args -> PariGen.gen

  (* `bnrclassnolist ctx args` invokes PARI/GP `bnrclassnolist` via `lib/math/nf` `Bnr (bnrclassnolist)`.

     Equivalents: PARI/GP `bnrclassnolist`. *)
  val bnrclassnolist : PariGen.ctx -> args -> PariGen.gen

  (* `bnrcompositum ctx args` invokes PARI/GP `bnrcompositum` via `lib/math/nf` `Bnr (bnrcompositum)`.

     Equivalents: PARI/GP `bnrcompositum`. *)
  val bnrcompositum : PariGen.ctx -> args -> PariGen.gen

  (* `bnrconductor ctx args` invokes PARI/GP `bnrconductor` via `lib/math/nf` `Bnr (bnrconductor)`.

     Equivalents: PARI/GP `bnrconductor`. *)
  val bnrconductor : PariGen.ctx -> args -> PariGen.gen

  (* `bnrconductorofchar ctx args` invokes PARI/GP `bnrconductorofchar` via `lib/math/nf` `Bnr (bnrconductorofchar)`.

     Equivalents: PARI/GP `bnrconductorofchar`. *)
  val bnrconductorofchar : PariGen.ctx -> args -> PariGen.gen

  (* `bnrdisc ctx args` invokes PARI/GP `bnrdisc` via `lib/math/nf` `Bnr (bnrdisc)`.

     Equivalents: PARI/GP `bnrdisc`. *)
  val bnrdisc : PariGen.ctx -> args -> PariGen.gen

  (* `bnrdisclist ctx args` invokes PARI/GP `bnrdisclist` via `lib/math/nf` `Bnr (bnrdisclist)`.

     Equivalents: PARI/GP `bnrdisclist`. *)
  val bnrdisclist : PariGen.ctx -> args -> PariGen.gen

  (* `bnrgaloisapply ctx args` invokes PARI/GP `bnrgaloisapply` via `lib/math/nf` `Bnr (bnrgaloisapply)`.

     Equivalents: PARI/GP `bnrgaloisapply`. *)
  val bnrgaloisapply : PariGen.ctx -> args -> PariGen.gen

  (* `bnrgaloismatrix ctx args` invokes PARI/GP `bnrgaloismatrix` via `lib/math/nf` `Bnr (bnrgaloismatrix)`.

     Equivalents: PARI/GP `bnrgaloismatrix`. *)
  val bnrgaloismatrix : PariGen.ctx -> args -> PariGen.gen

  (* `bnrinit ctx args` invokes PARI/GP `bnrinit` via `lib/math/nf` `Bnr (bnrinit)`.

     Equivalents: PARI/GP `bnrinit`. *)
  val bnrinit : PariGen.ctx -> args -> PariGen.gen

  (* `bnrisconductor ctx args` invokes PARI/GP `bnrisconductor` via `lib/math/nf` `Bnr (bnrisconductor)`.

     Equivalents: PARI/GP `bnrisconductor`. *)
  val bnrisconductor : PariGen.ctx -> args -> PariGen.gen

  (* `bnrisgalois ctx args` invokes PARI/GP `bnrisgalois` via `lib/math/nf` `Bnr (bnrisgalois)`.

     Equivalents: PARI/GP `bnrisgalois`. *)
  val bnrisgalois : PariGen.ctx -> args -> PariGen.gen

  (* `bnrisprincipal ctx args` invokes PARI/GP `bnrisprincipal` via `lib/math/nf` `Bnr (bnrisprincipal)`.

     Equivalents: PARI/GP `bnrisprincipal`. *)
  val bnrisprincipal : PariGen.ctx -> args -> PariGen.gen

  (* `bnrmap ctx args` invokes PARI/GP `bnrmap` via `lib/math/nf` `Bnr (bnrmap)`.

     Equivalents: PARI/GP `bnrmap`. *)
  val bnrmap : PariGen.ctx -> args -> PariGen.gen

  (* `bnrrootnumber ctx args` invokes PARI/GP `bnrrootnumber` via `lib/math/nf` `Bnr (bnrrootnumber)`.

     Equivalents: PARI/GP `bnrrootnumber`. *)
  val bnrrootnumber : PariGen.ctx -> args -> PariGen.gen

  (* `bnrstark ctx args` invokes PARI/GP `bnrstark` via `lib/math/nf` `Bnr (bnrstark)`.

     Equivalents: PARI/GP `bnrstark`. *)
  val bnrstark : PariGen.ctx -> args -> PariGen.gen

  (* `bnrstarkunit ctx args` invokes PARI/GP `bnrstarkunit` via `lib/math/nf` `Bnr (bnrstarkunit)`.

     Equivalents: PARI/GP `bnrstarkunit`. *)
  val bnrstarkunit : PariGen.ctx -> args -> PariGen.gen

  (* `galoischardet ctx args` invokes PARI/GP `galoischardet` via `lib/math/nf` `Galois (galoischardet)`.

     Equivalents: PARI/GP `galoischardet`. *)
  val galoischardet : PariGen.ctx -> args -> PariGen.gen

  (* `galoischarpoly ctx args` invokes PARI/GP `galoischarpoly` via `lib/math/nf` `Galois (galoischarpoly)`.

     Equivalents: PARI/GP `galoischarpoly`. *)
  val galoischarpoly : PariGen.ctx -> args -> PariGen.gen

  (* `galoischartable ctx args` invokes PARI/GP `galoischartable` via `lib/math/nf` `Galois (galoischartable)`.

     Equivalents: PARI/GP `galoischartable`. *)
  val galoischartable : PariGen.ctx -> args -> PariGen.gen

  (* `galoisconjclasses ctx args` invokes PARI/GP `galoisconjclasses` via `lib/math/nf` `Galois (galoisconjclasses)`.

     Equivalents: PARI/GP `galoisconjclasses`. *)
  val galoisconjclasses : PariGen.ctx -> args -> PariGen.gen

  (* `galoisexport ctx args` invokes PARI/GP `galoisexport` via `lib/math/nf` `Galois (galoisexport)`.

     Equivalents: PARI/GP `galoisexport`. *)
  val galoisexport : PariGen.ctx -> args -> PariGen.gen

  (* `galoisfixedfield ctx args` invokes PARI/GP `galoisfixedfield` via `lib/math/nf` `Galois (galoisfixedfield)`.

     Equivalents: PARI/GP `galoisfixedfield`. *)
  val galoisfixedfield : PariGen.ctx -> args -> PariGen.gen

  (* `galoisgetgroup ctx args` invokes PARI/GP `galoisgetgroup` via `lib/math/nf` `Galois (galoisgetgroup)`.

     Equivalents: PARI/GP `galoisgetgroup`. *)
  val galoisgetgroup : PariGen.ctx -> args -> PariGen.gen

  (* `galoisgetname ctx args` invokes PARI/GP `galoisgetname` via `lib/math/nf` `Galois (galoisgetname)`.

     Equivalents: PARI/GP `galoisgetname`. *)
  val galoisgetname : PariGen.ctx -> args -> PariGen.gen

  (* `galoisgetpol ctx args` invokes PARI/GP `galoisgetpol` via `lib/math/nf` `Galois (galoisgetpol)`.

     Equivalents: PARI/GP `galoisgetpol`. *)
  val galoisgetpol : PariGen.ctx -> args -> PariGen.gen

  (* `galoisidentify ctx args` invokes PARI/GP `galoisidentify` via `lib/math/nf` `Galois (galoisidentify)`.

     Equivalents: PARI/GP `galoisidentify`. *)
  val galoisidentify : PariGen.ctx -> args -> PariGen.gen

  (* `galoisinit ctx args` invokes PARI/GP `galoisinit` via `lib/math/nf` `Galois (galoisinit)`.

     Equivalents: PARI/GP `galoisinit`. *)
  val galoisinit : PariGen.ctx -> args -> PariGen.gen

  (* `galoisisabelian ctx args` invokes PARI/GP `galoisisabelian` via `lib/math/nf` `Galois (galoisisabelian)`.

     Equivalents: PARI/GP `galoisisabelian`. *)
  val galoisisabelian : PariGen.ctx -> args -> PariGen.gen

  (* `galoisisnormal ctx args` invokes PARI/GP `galoisisnormal` via `lib/math/nf` `Galois (galoisisnormal)`.

     Equivalents: PARI/GP `galoisisnormal`. *)
  val galoisisnormal : PariGen.ctx -> args -> PariGen.gen

  (* `galoisorder ctx args` invokes PARI/GP `galoisorder` via `lib/math/nf` `Galois (galoisorder)`.

     Equivalents: PARI/GP `galoisorder`. *)
  val galoisorder : PariGen.ctx -> args -> PariGen.gen

  (* `galoispermtopol ctx args` invokes PARI/GP `galoispermtopol` via `lib/math/nf` `Galois (galoispermtopol)`.

     Equivalents: PARI/GP `galoispermtopol`. *)
  val galoispermtopol : PariGen.ctx -> args -> PariGen.gen

  (* `galoissplittinginit ctx args` invokes PARI/GP `galoissplittinginit` via `lib/math/nf` `Galois (galoissplittinginit)`.

     Equivalents: PARI/GP `galoissplittinginit`. *)
  val galoissplittinginit : PariGen.ctx -> args -> PariGen.gen

  (* `galoissubcyclo ctx args` invokes PARI/GP `galoissubcyclo` via `lib/math/nf` `Galois (galoissubcyclo)`.

     Equivalents: PARI/GP `galoissubcyclo`. *)
  val galoissubcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `galoissubfields ctx args` invokes PARI/GP `galoissubfields` via `lib/math/nf` `Galois (galoissubfields)`.

     Equivalents: PARI/GP `galoissubfields`. *)
  val galoissubfields : PariGen.ctx -> args -> PariGen.gen

  (* `galoissubgroups ctx args` invokes PARI/GP `galoissubgroups` via `lib/math/nf` `Galois (galoissubgroups)`.

     Equivalents: PARI/GP `galoissubgroups`. *)
  val galoissubgroups : PariGen.ctx -> args -> PariGen.gen

  (* `gcharalgebraic ctx args` invokes PARI/GP `gcharalgebraic` via `lib/math/nf` `GChar (gcharalgebraic)`.

     Equivalents: PARI/GP `gcharalgebraic`. *)
  val gcharalgebraic : PariGen.ctx -> args -> PariGen.gen

  (* `gcharconductor ctx args` invokes PARI/GP `gcharconductor` via `lib/math/nf` `GChar (gcharconductor)`.

     Equivalents: PARI/GP `gcharconductor`. *)
  val gcharconductor : PariGen.ctx -> args -> PariGen.gen

  (* `gcharduallog ctx args` invokes PARI/GP `gcharduallog` via `lib/math/nf` `GChar (gcharduallog)`.

     Equivalents: PARI/GP `gcharduallog`. *)
  val gcharduallog : PariGen.ctx -> args -> PariGen.gen

  (* `gchareval ctx args` invokes PARI/GP `gchareval` via `lib/math/nf` `GChar (gchareval)`.

     Equivalents: PARI/GP `gchareval`. *)
  val gchareval : PariGen.ctx -> args -> PariGen.gen

  (* `gcharidentify ctx args` invokes PARI/GP `gcharidentify` via `lib/math/nf` `GChar (gcharidentify)`.

     Equivalents: PARI/GP `gcharidentify`. *)
  val gcharidentify : PariGen.ctx -> args -> PariGen.gen

  (* `gcharinit ctx args` invokes PARI/GP `gcharinit` via `lib/math/nf` `GChar (gcharinit)`.

     Equivalents: PARI/GP `gcharinit`. *)
  val gcharinit : PariGen.ctx -> args -> PariGen.gen

  (* `gcharisalgebraic ctx args` invokes PARI/GP `gcharisalgebraic` via `lib/math/nf` `GChar (gcharisalgebraic)`.

     Equivalents: PARI/GP `gcharisalgebraic`. *)
  val gcharisalgebraic : PariGen.ctx -> args -> PariGen.gen

  (* `gcharlocal ctx args` invokes PARI/GP `gcharlocal` via `lib/math/nf` `GChar (gcharlocal)`.

     Equivalents: PARI/GP `gcharlocal`. *)
  val gcharlocal : PariGen.ctx -> args -> PariGen.gen

  (* `gcharlog ctx args` invokes PARI/GP `gcharlog` via `lib/math/nf` `GChar (gcharlog)`.

     Equivalents: PARI/GP `gcharlog`. *)
  val gcharlog : PariGen.ctx -> args -> PariGen.gen

  (* `gcharnewprec ctx args` invokes PARI/GP `gcharnewprec` via `lib/math/nf` `GChar (gcharnewprec)`.

     Equivalents: PARI/GP `gcharnewprec`. *)
  val gcharnewprec : PariGen.ctx -> args -> PariGen.gen

  (* `nfgrunwaldwang ctx args` invokes PARI/GP `nfgrunwaldwang` via `lib/math/nf` `Bnr (nfgrunwaldwang)`.

     Equivalents: PARI/GP `nfgrunwaldwang`. *)
  val nfgrunwaldwang : PariGen.ctx -> args -> PariGen.gen

  (* `nflist ctx args` invokes PARI/GP `nflist` via `lib/math/nf` `NfTables (nflist)`.

     Equivalents: PARI/GP `nflist`. *)
  val nflist : PariGen.ctx -> args -> PariGen.gen

  (* `nfresolvent ctx args` invokes PARI/GP `nfresolvent` via `lib/math/nf` `Galois (nfresolvent)`.

     Equivalents: PARI/GP `nfresolvent`. *)
  val nfresolvent : PariGen.ctx -> args -> PariGen.gen

  (* `subcyclohminus ctx args` invokes PARI/GP `subcyclohminus` via `lib/math/nf` `NfTables (subcyclohminus)`.

     Equivalents: PARI/GP `subcyclohminus`. *)
  val subcyclohminus : PariGen.ctx -> args -> PariGen.gen

  (* `subcycloiwasawa ctx args` invokes PARI/GP `subcycloiwasawa` via `lib/math/nf` `NfTables (subcycloiwasawa)`.

     Equivalents: PARI/GP `subcycloiwasawa`. *)
  val subcycloiwasawa : PariGen.ctx -> args -> PariGen.gen

  (* `subcyclopclgp ctx args` invokes PARI/GP `subcyclopclgp` via `lib/math/nf` `NfTables (subcyclopclgp)`.

     Equivalents: PARI/GP `subcyclopclgp`. *)
  val subcyclopclgp : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number fields relative (45 functions) ---- *)

  (* `nfdetint ctx args` invokes PARI/GP `nfdetint` via `lib/math/nf` `Rnf (nfdetint)`.

     Equivalents: PARI/GP `nfdetint`. *)
  val nfdetint : PariGen.ctx -> args -> PariGen.gen

  (* `nfhnf ctx args` invokes PARI/GP `nfhnf` via `lib/math/nf` `Rnf (nfhnf)`.

     Equivalents: PARI/GP `nfhnf`. *)
  val nfhnf : PariGen.ctx -> args -> PariGen.gen

  (* `nfhnfmod ctx args` invokes PARI/GP `nfhnfmod` via `lib/math/nf` `Rnf (nfhnfmod)`.

     Equivalents: PARI/GP `nfhnfmod`. *)
  val nfhnfmod : PariGen.ctx -> args -> PariGen.gen

  (* `nfsnf ctx args` invokes PARI/GP `nfsnf` via `lib/math/nf` `Rnf (nfsnf)`.

     Equivalents: PARI/GP `nfsnf`. *)
  val nfsnf : PariGen.ctx -> args -> PariGen.gen

  (* `rnfalgtobasis ctx args` invokes PARI/GP `rnfalgtobasis` via `lib/math/nf` `Rnf (rnfalgtobasis)`.

     Equivalents: PARI/GP `rnfalgtobasis`. *)
  val rnfalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfbasis ctx args` invokes PARI/GP `rnfbasis` via `lib/math/nf` `Rnf (rnfbasis)`.

     Equivalents: PARI/GP `rnfbasis`. *)
  val rnfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfbasistoalg ctx args` invokes PARI/GP `rnfbasistoalg` via `lib/math/nf` `Rnf (rnfbasistoalg)`.

     Equivalents: PARI/GP `rnfbasistoalg`. *)
  val rnfbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `rnfcharpoly ctx args` invokes PARI/GP `rnfcharpoly` via `lib/math/nf` `Rnf (rnfcharpoly)`.

     Equivalents: PARI/GP `rnfcharpoly`. *)
  val rnfcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `rnfconductor ctx args` invokes PARI/GP `rnfconductor` via `lib/math/nf` `Rnf (rnfconductor)`.

     Equivalents: PARI/GP `rnfconductor`. *)
  val rnfconductor : PariGen.ctx -> args -> PariGen.gen

  (* `rnfdedekind ctx args` invokes PARI/GP `rnfdedekind` via `lib/math/nf` `Rnf (rnfdedekind)`.

     Equivalents: PARI/GP `rnfdedekind`. *)
  val rnfdedekind : PariGen.ctx -> args -> PariGen.gen

  (* `rnfdet ctx args` invokes PARI/GP `rnfdet` via `lib/math/nf` `Rnf (rnfdet)`.

     Equivalents: PARI/GP `rnfdet`. *)
  val rnfdet : PariGen.ctx -> args -> PariGen.gen

  (* `rnfdisc ctx args` invokes PARI/GP `rnfdisc` via `lib/math/nf` `Rnf (rnfdisc)`.

     Equivalents: PARI/GP `rnfdisc`. *)
  val rnfdisc : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltabstorel ctx args` invokes PARI/GP `rnfeltabstorel` via `lib/math/nf` `Rnf (rnfeltabstorel)`.

     Equivalents: PARI/GP `rnfeltabstorel`. *)
  val rnfeltabstorel : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltdown ctx args` invokes PARI/GP `rnfeltdown` via `lib/math/nf` `Rnf (rnfeltdown)`.

     Equivalents: PARI/GP `rnfeltdown`. *)
  val rnfeltdown : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltnorm ctx args` invokes PARI/GP `rnfeltnorm` via `lib/math/nf` `Rnf (rnfeltnorm)`.

     Equivalents: PARI/GP `rnfeltnorm`. *)
  val rnfeltnorm : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltreltoabs ctx args` invokes PARI/GP `rnfeltreltoabs` via `lib/math/nf` `Rnf (rnfeltreltoabs)`.

     Equivalents: PARI/GP `rnfeltreltoabs`. *)
  val rnfeltreltoabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfelttrace ctx args` invokes PARI/GP `rnfelttrace` via `lib/math/nf` `Rnf (rnfelttrace)`.

     Equivalents: PARI/GP `rnfelttrace`. *)
  val rnfelttrace : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltup ctx args` invokes PARI/GP `rnfeltup` via `lib/math/nf` `Rnf (rnfeltup)`.

     Equivalents: PARI/GP `rnfeltup`. *)
  val rnfeltup : PariGen.ctx -> args -> PariGen.gen

  (* `rnfequation ctx args` invokes PARI/GP `rnfequation` via `lib/math/nf` `Rnf (rnfequation)`.

     Equivalents: PARI/GP `rnfequation`. *)
  val rnfequation : PariGen.ctx -> args -> PariGen.gen

  (* `rnfhnfbasis ctx args` invokes PARI/GP `rnfhnfbasis` via `lib/math/nf` `Rnf (rnfhnfbasis)`.

     Equivalents: PARI/GP `rnfhnfbasis`. *)
  val rnfhnfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealabstorel ctx args` invokes PARI/GP `rnfidealabstorel` via `lib/math/nf` `Rnf (rnfidealabstorel)`.

     Equivalents: PARI/GP `rnfidealabstorel`. *)
  val rnfidealabstorel : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealdown ctx args` invokes PARI/GP `rnfidealdown` via `lib/math/nf` `Rnf (rnfidealdown)`.

     Equivalents: PARI/GP `rnfidealdown`. *)
  val rnfidealdown : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealfactor ctx args` invokes PARI/GP `rnfidealfactor` via `lib/math/nf` `Rnf (rnfidealfactor)`.

     Equivalents: PARI/GP `rnfidealfactor`. *)
  val rnfidealfactor : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealhnf ctx args` invokes PARI/GP `rnfidealhnf` via `lib/math/nf` `Rnf (rnfidealhnf)`.

     Equivalents: PARI/GP `rnfidealhnf`. *)
  val rnfidealhnf : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealmul ctx args` invokes PARI/GP `rnfidealmul` via `lib/math/nf` `Rnf (rnfidealmul)`.

     Equivalents: PARI/GP `rnfidealmul`. *)
  val rnfidealmul : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealnormabs ctx args` invokes PARI/GP `rnfidealnormabs` via `lib/math/nf` `Rnf (rnfidealnormabs)`.

     Equivalents: PARI/GP `rnfidealnormabs`. *)
  val rnfidealnormabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealnormrel ctx args` invokes PARI/GP `rnfidealnormrel` via `lib/math/nf` `Rnf (rnfidealnormrel)`.

     Equivalents: PARI/GP `rnfidealnormrel`. *)
  val rnfidealnormrel : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealprimedec ctx args` invokes PARI/GP `rnfidealprimedec` via `lib/math/nf` `Rnf (rnfidealprimedec)`.

     Equivalents: PARI/GP `rnfidealprimedec`. *)
  val rnfidealprimedec : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealreltoabs ctx args` invokes PARI/GP `rnfidealreltoabs` via `lib/math/nf` `Rnf (rnfidealreltoabs)`.

     Equivalents: PARI/GP `rnfidealreltoabs`. *)
  val rnfidealreltoabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealtwoelt ctx args` invokes PARI/GP `rnfidealtwoelt` via `lib/math/nf` `Rnf (rnfidealtwoelt)`.

     Equivalents: PARI/GP `rnfidealtwoelt`. *)
  val rnfidealtwoelt : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealup ctx args` invokes PARI/GP `rnfidealup` via `lib/math/nf` `Rnf (rnfidealup)`.

     Equivalents: PARI/GP `rnfidealup`. *)
  val rnfidealup : PariGen.ctx -> args -> PariGen.gen

  (* `rnfinit ctx args` invokes PARI/GP `rnfinit` via `lib/math/nf` `Rnf (rnfinit)`.

     Equivalents: PARI/GP `rnfinit`. *)
  val rnfinit : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisabelian ctx args` invokes PARI/GP `rnfisabelian` via `lib/math/nf` `Rnf (rnfisabelian)`.

     Equivalents: PARI/GP `rnfisabelian`. *)
  val rnfisabelian : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisfree ctx args` invokes PARI/GP `rnfisfree` via `lib/math/nf` `Rnf (rnfisfree)`.

     Equivalents: PARI/GP `rnfisfree`. *)
  val rnfisfree : PariGen.ctx -> args -> PariGen.gen

  (* `rnfislocalcyclo ctx args` invokes PARI/GP `rnfislocalcyclo` via `lib/math/nf` `Rnf (rnfislocalcyclo)`.

     Equivalents: PARI/GP `rnfislocalcyclo`. *)
  val rnfislocalcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisnorm ctx args` invokes PARI/GP `rnfisnorm` via `lib/math/nf` `Rnf (rnfisnorm)`.

     Equivalents: PARI/GP `rnfisnorm`. *)
  val rnfisnorm : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisnorminit ctx args` invokes PARI/GP `rnfisnorminit` via `lib/math/nf` `Rnf (rnfisnorminit)`.

     Equivalents: PARI/GP `rnfisnorminit`. *)
  val rnfisnorminit : PariGen.ctx -> args -> PariGen.gen

  (* `rnfkummer ctx args` invokes PARI/GP `rnfkummer` via `lib/math/nf` `Rnf (rnfkummer)`.

     Equivalents: PARI/GP `rnfkummer`. *)
  val rnfkummer : PariGen.ctx -> args -> PariGen.gen

  (* `rnflllgram ctx args` invokes PARI/GP `rnflllgram` via `lib/math/nf` `Rnf (rnflllgram)`.

     Equivalents: PARI/GP `rnflllgram`. *)
  val rnflllgram : PariGen.ctx -> args -> PariGen.gen

  (* `rnfnormgroup ctx args` invokes PARI/GP `rnfnormgroup` via `lib/math/nf` `Rnf (rnfnormgroup)`.

     Equivalents: PARI/GP `rnfnormgroup`. *)
  val rnfnormgroup : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpolred ctx args` invokes PARI/GP `rnfpolred` via `lib/math/nf` `Rnf (rnfpolred)`.

     Equivalents: PARI/GP `rnfpolred`. *)
  val rnfpolred : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpolredabs ctx args` invokes PARI/GP `rnfpolredabs` via `lib/math/nf` `Rnf (rnfpolredabs)`.

     Equivalents: PARI/GP `rnfpolredabs`. *)
  val rnfpolredabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpolredbest ctx args` invokes PARI/GP `rnfpolredbest` via `lib/math/nf` `Rnf (rnfpolredbest)`.

     Equivalents: PARI/GP `rnfpolredbest`. *)
  val rnfpolredbest : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpseudobasis ctx args` invokes PARI/GP `rnfpseudobasis` via `lib/math/nf` `Rnf (rnfpseudobasis)`.

     Equivalents: PARI/GP `rnfpseudobasis`. *)
  val rnfpseudobasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfsteinitz ctx args` invokes PARI/GP `rnfsteinitz` via `lib/math/nf` `Rnf (rnfsteinitz)`.

     Equivalents: PARI/GP `rnfsteinitz`. *)
  val rnfsteinitz : PariGen.ctx -> args -> PariGen.gen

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

  (* ---- Operators (22 functions) ---- *)

  (* `bestappr ctx args` invokes PARI/GP `bestappr` via `lib/math/poly` `PolyFactor (bestappr)`.

     Equivalents: PARI/GP `bestappr`. *)
  val bestappr : PariGen.ctx -> args -> PariGen.gen

  (* `bestapprPade ctx args` invokes PARI/GP `bestapprPade` via `lib/math/poly` `PolyFactor (bestapprPade)`.

     Equivalents: PARI/GP `bestapprPade`. *)
  val bestapprPade : PariGen.ctx -> args -> PariGen.gen

  (* `bestapprnf ctx args` invokes PARI/GP `bestapprnf` via `lib/math/nf` `Nf` (`bestApprNf`).

     Equivalents: PARI/GP `bestapprnf`. *)
  val bestapprnf : PariGen.ctx -> args -> PariGen.gen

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

  (* ---- Polynomials (65 functions) ---- *)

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

  (* `thue ctx args` invokes PARI/GP `thue` via `lib/math/nf` `Thue (thue)`.

     Equivalents: PARI/GP `thue`. *)
  val thue : PariGen.ctx -> args -> PariGen.gen

  (* `thueinit ctx args` invokes PARI/GP `thueinit` via `lib/math/nf` `Thue (thueinit)`.

     Equivalents: PARI/GP `thueinit`. *)
  val thueinit : PariGen.ctx -> args -> PariGen.gen

  (* ---- Programming (13 functions) ---- *)

  (* `forcomposite ctx args body` runs PARI/GP `_forcomposite_init` iterator via `lib/math/nt` `MathIter.composites`.

     Equivalents: PARI/GP `_forcomposite_init`. *)
  val forcomposite : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `fordiv ctx args body` runs PARI/GP `fordiv` iterator via `lib/math/nt` `MathIter.divisors`.

     Equivalents: PARI/GP `fordiv`. *)
  val fordiv : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `fordivfactored ctx args body` runs PARI/GP `fordivfactored` iterator via `lib/math/nt` `MathIter.divisorsFactored`.

     Equivalents: PARI/GP `fordivfactored`. *)
  val fordivfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forell ctx args body` runs PARI/GP `forell` iterator via `lib/math/curve` `EllDb` (`forEll`).

     Equivalents: PARI/GP `forell`. *)
  val forell : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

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

  (* ---- Quadratic (23 functions) ---- *)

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

  (* `quadclassunit ctx args` invokes PARI/GP `quadclassunit` via `lib/math/nf` `QuadField (quadclassunit)`.

     Equivalents: PARI/GP `quadclassunit`. *)
  val quadclassunit : PariGen.ctx -> args -> PariGen.gen

  (* `quaddisc ctx args` invokes PARI/GP `quaddisc` via `lib/math/nf` `QuadField (quaddisc)`.

     Equivalents: PARI/GP `quaddisc`. *)
  val quaddisc : PariGen.ctx -> args -> PariGen.gen

  (* `quadgen ctx args` invokes PARI/GP `quadgen` via `lib/math/nf` `QuadField (quadgen)`.

     Equivalents: PARI/GP `quadgen`. *)
  val quadgen : PariGen.ctx -> args -> PariGen.gen

  (* `quadhilbert ctx args` invokes PARI/GP `quadhilbert` via `lib/math/nf` `QuadField (quadhilbert)`.

     Equivalents: PARI/GP `quadhilbert`. *)
  val quadhilbert : PariGen.ctx -> args -> PariGen.gen

  (* `quadpoly ctx args` invokes PARI/GP `quadpoly` via `lib/math/nf` `QuadField (quadpoly)`.

     Equivalents: PARI/GP `quadpoly`. *)
  val quadpoly : PariGen.ctx -> args -> PariGen.gen

  (* `quadray ctx args` invokes PARI/GP `quadray` via `lib/math/nf` `QuadField (quadray)`.

     Equivalents: PARI/GP `quadray`. *)
  val quadray : PariGen.ctx -> args -> PariGen.gen

  (* `quadregulator ctx args` invokes PARI/GP `quadregulator` via `lib/math/nf` `QuadField (quadregulator)`.

     Equivalents: PARI/GP `quadregulator`. *)
  val quadregulator : PariGen.ctx -> args -> PariGen.gen

  (* `quadunit ctx args` invokes PARI/GP `quadunit` via `lib/math/nf` `QuadField (quadunit)`.

     Equivalents: PARI/GP `quadunit`. *)
  val quadunit : PariGen.ctx -> args -> PariGen.gen

  (* `quadunitindex ctx args` invokes PARI/GP `quadunitindex` via `lib/math/nf` `QuadField (quadunitindex)`.

     Equivalents: PARI/GP `quadunitindex`. *)
  val quadunitindex : PariGen.ctx -> args -> PariGen.gen

  (* `quadunitnorm ctx args` invokes PARI/GP `quadunitnorm` via `lib/math/nf` `QuadField (quadunitnorm)`.

     Equivalents: PARI/GP `quadunitnorm`. *)
  val quadunitnorm : PariGen.ctx -> args -> PariGen.gen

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
