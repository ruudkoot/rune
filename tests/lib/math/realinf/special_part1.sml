(* libraries: rational math/algebra test/unit *)
(* Unit tests for SpecialBall Part 1 (M7 of docs/plans/lib/realinf.md):
   bernoulliRat / bernoulli, Gamma/rgamma/lgamma/digamma/polygamma/beta/lbeta,
   factorial/risingFactorial/binomial, incomplete lowerGamma/upperGamma/
   regGammaP/regGammaQ/regBetaI, erf/erfc/erfi/erfinv/erfcinv, Fresnel S/C,
   and Ei/E1/En/li/Si/Ci/Shi/Chi against 140-digit mpmath & Arb golden vectors,
   reflection/duplication/complement identities, and branch-cut widening. *)
structure SpecialPart1Test =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf: " ^ s)

  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun expectRBMatch (label : string, minAcc : int, b : RB.t, refStr : string) : unit =
    let
      val refB = RB.addError2Exp (Option.valOf (RB.fromString 384 refStr), z ~420)
    in
      Expect.that (label ^ "-finite (got " ^ RB.toBallString (12, b) ^ ")", RB.isFinite b);
      Expect.that (label ^ "-acc (got " ^ Int.toString (RB.relAccuracyBits b) ^ ")",
        RB.relAccuracyBits b >= minAcc);
      Expect.that (label ^ "-overlaps (got " ^ RB.toBallString (15, b) ^ ")",
        RB.overlaps (b, refB))
    end

  fun expectCBMatch (label : string, minAcc : int, zb : CB.t, reStr : string, imStr : string) : unit =
    let
      val reB = RB.addError2Exp (Option.valOf (RB.fromString 384 reStr), z ~420)
      val imB = RB.addError2Exp (Option.valOf (RB.fromString 384 imStr), z ~420)
    in
      Expect.that (label ^ "-finite (got " ^ CB.toBallString (12, zb) ^ ")", CB.isFinite zb);
      Expect.that (label ^ "-acc (got " ^ Int.toString (CB.relAccuracyBits zb) ^ ")",
        CB.relAccuracyBits zb >= minAcc);
      Expect.that (label ^ "-re-overlaps", RB.overlaps (CB.re zb, reB));
      Expect.that (label ^ "-im-overlaps", RB.overlaps (CB.im zb, imB))
    end

  fun expectRBIndet (label : string, b : RB.t) : unit =
    Expect.that (label ^ " expected indeterminate, got " ^ RB.toBallString (12, b),
      not (RB.isFinite b))

  fun expectCBIndet (label : string, zb : CB.t) : unit =
    Expect.that (label ^ " expected indeterminate, got " ^ CB.toBallString (12, zb),
      not (CB.isFinite zb))

  (* ---- 1. Bernoulli numbers ---- *)
  fun testBernoulli () =
    let
      val b20 = R.make (zs "~174611", z 330)
      val b40 = R.make (zs "~261082718496449122051", z 13530)
      val b60 = R.make (zs "~1215233140483755572040304994079820246041491", z 56786730)
    in
      Expect.raises ("bernoulliRat-neg",
        fn MathError.Error {kind = MathError.Domain, ...} => true | _ => false,
        fn () => SB.bernoulliRat ~1);
      Expect.that ("B_0", R.compare (SB.bernoulliRat 0, R.one) = EQUAL);
      Expect.that ("B_1", R.compare (SB.bernoulliRat 1, q (~1, 2)) = EQUAL);
      Expect.that ("B_2", R.compare (SB.bernoulliRat 2, q (1, 6)) = EQUAL);
      Expect.that ("B_3", R.compare (SB.bernoulliRat 3, R.zero) = EQUAL);
      Expect.that ("B_4", R.compare (SB.bernoulliRat 4, q (~1, 30)) = EQUAL);
      Expect.that ("B_5", R.compare (SB.bernoulliRat 5, R.zero) = EQUAL);
      Expect.that ("B_6", R.compare (SB.bernoulliRat 6, q (1, 42)) = EQUAL);
      Expect.that ("B_10", R.compare (SB.bernoulliRat 10, q (5, 66)) = EQUAL);
      Expect.that ("B_20", R.compare (SB.bernoulliRat 20, b20) = EQUAL);
      Expect.that ("B_40", R.compare (SB.bernoulliRat 40, b40) = EQUAL);
      Expect.that ("B_60", R.compare (SB.bernoulliRat 60, b60) = EQUAL);

      Expect.that ("bernoulli-ball-2", RB.overlaps (SB.bernoulli 256 2, RB.fromRational 256 (q (1, 6))));
      Expect.that ("bernoulli-ball-40", RB.overlaps (SB.bernoulli 256 40, RB.fromRational 256 b40));
      Expect.that ("bernoulli-ball-60", RB.overlaps (SB.bernoulli 256 60, RB.fromRational 256 b60));
      (* Regression: B_n for n > 4000 must use full Stirling accuracy without truncating at B_2 *)
      expectRBMatch ("bernoulli-ball-4002", 110, SB.bernoulli 128 4002,
        "2.830147944628245701563100751519760845642398068012105912146796265674827953237497599251234805579804889164984876498909748336694311317110715297e+9486")
    end

  (* ---- 2. Gamma, rgamma, lgamma, digamma, polygamma, beta, factorial, incomplete ---- *)
  fun testGammaBetaFamily () =
    let
      val sp_gamma_2_3 = "1.1667119051981603450418814412029179385339943497194688939702066638729916194717648850162013814974837205143559944621953887265231728233738110037"
      val sp_rgamma_2_3 = "0.85710962195946295891597699760331039242431788375852699445309263002172136592380481290920339361938553586087772824390541400520659425448883824019"
      val sp_rgamma_neg1_5 = "0.42314218766081721521105958867057943938303797199674914263306429128298185133112006086505774515158052258227126092977128051376744862111962214977"
      val sp_lgamma_2_3 = "0.15418945495963058108991791148922317269570397608961402272570768556406857691921252005312932294543539860315931870794979941094445372044174678769"
      val sp_digamma_2_3 = "0.60003988036396957513806959519212096456465581415960046843764435129993884506665374351206763391009113941154407079350311170278843359601354301882"
      val sp_polygamma_2_2_3 = "-0.28813024337293975154823777910577137078308494658452477099642217942062142139686692147725264283206892106907284952675311209210544033107748105948"
      val sp_beta_2_3_3_7 = "0.040549575738262006734600615248955923727221263398027795711062049216728597684353552118825134481924461010999242395045832897288066562217848972651"
      val sp_lbeta_2_3_3_7 = "-3.2052299611570274912854018979864695411969712272071806110882861132710353922239676629300574218741820152444519774602093277246095235526555804481"
      val sp_lowerGamma_2_3_1_5 = "0.41200647784878673861496529035831207825395918868339263786920516506665167448872343011882522882439866765345631366518033500652196144387208646339"
      val sp_upperGamma_2_3_1_5 = "0.75470542734937360642691615084460586028003516103607625610100149880633994498304145489737615267308505286089968079701505372000121137950172454026"
      val sp_regGammaP_2_3_1_5 = "0.3531347164738234511734458224629017269087606951459989274294916479539173339120821952936530713843953920612057848765879663688790540357872069528"
      val sp_regGammaQ_2_3_1_5 = "0.6468652835261765488265541775370982730912393048540010725705083520460826660879178047063469286156046079387942151234120336311209459642127930472"
      val sp_regBetaI_2_3_3_7_0_4 = "0.55830040879769319949644757666993730470372214904737507827528137519894669898093612787458204325570297438093320997219586232042269181760332830461"
      val sp_regBetaI_0_5_0_25_0_8 = "0.47874640712638659082206008481454777953258676589604151704526316857075962378733060581573711369190334856189743744254311352442858749261652818096"

      val sp_gammaC_re = "0.64486920367827998629426695377111099409516999046830326125779121121332608318978042130179280253788834612330238272406809326270479771422125062222"
      val sp_gammaC_im = "-0.031111571568832367690456320618119536222818858927558639051913086580785056231191740744553288946786163323286418420436750322014647341830234567881"
      val sp_rgammaC_re = "1.5471010875601266650106889318462322399865681239871893088206622615582770960676540898145614682716867748738494705408115267183998038588751690501"
      val sp_rgammaC_im = "0.074639548508907100439014627822609983656135924817629910027664224109611483233482119908290359851633835016708572085362283715525033818620565904169"
      val sp_lgammaC_re = "-0.43754534072724916101582231629515392175428863405089092672173080487707088941356512005549687784224922466657811141653784433461189190340317459199"
      val sp_lgammaC_im = "-0.048207399334792944049240120832601876749243733346757173875549279010093401917658660987821321706502539418317402879933207268243243282106294525903"
      val sp_digammaC_re = "0.12718376776481314939591025115986550739029761348625420435131071463435240207424361125487169018391368610963264234220927282053868606226889062256"
      val sp_digammaC_im = "0.75404399195989710456190726994986175724555552813786545577996964006382159608091804466544225541604723297831188006690345703228876213049536945374"
      val sp_polygammaC_2_re = "-0.12564431775414478696835932268608140575450774784049888573195955193260911850210234349708801030996021378750501506847436185891159359727441731544"
      val sp_polygammaC_2_im = "0.73659942682233758992665359513097985080157218131515118366635596556151054223143057578178785380444569626503408664496570533896047245358093848664"
      val sp_betaC_re = "0.1971788367631526214617865176664316048650978555461439566160429339723826866169869103492954078929874906276067476362051825644547534268072150455"
      val sp_betaC_im = "-0.016017688442949275139204802104070969764807105450822355759107178792341243481836656236212790967176593309119994809357317747734616687566095323311"
      val sp_lowerGammaC_re = "0.22298473793493805098013373306704890201774708999199976636574175803878729429765325045656483795342481799940611903790946627377105259069964966291"
      val sp_lowerGammaC_im = "0.22646172780994974023494354870774743676365655628245858499609202275805839684685762479426922819663055912502620779287533103335626410473112099039"
      val sp_upperGammaC_re = "0.81077368975114508559859667764905519817125421335843563958467126985065444946442128024308734411806422385122666130115153474334122718919670296956"
      val sp_upperGammaC_im = "0.34540920897601324660183634215768557207584024950168334018862581646332230727040762208347368651309209814771856602567301037666903538449809131323"

      val x23 = RB.fromRational 256 (q (23, 10))
      val x37 = RB.fromRational 256 (q (37, 10))
      val x15 = RB.fromRational 256 (q (3, 2))
      val x04 = RB.fromRational 256 (q (2, 5))
      val z13 = CB.fromRationalPair 256 (q (13, 10), q (4, 5))
      val sC = CB.fromRationalPair 256 (q (5, 2), q (7, 10))
      val aC = CB.fromRationalPair 256 (q (3, 2), q (2, 5))
      val bC = CB.fromRationalPair 256 (q (11, 5), q (~3, 5))

      (* Branch cut test for lgammaComplex on (-inf, 0]: at -1.5 +/- 0.5i *)
      val lgUp = CB.fromRationalPair 128 (q (~3, 2), q (1, 2))
      val lgDn = CB.fromRationalPair 128 (q (~3, 2), q (~1, 2))
      val tenth = M.fromReal 0.1
      val lgCut = CB.rect (RB.fromMidRad (BF.fromRational (128, BF.ToNearestEven, q (~3, 2)), tenth),
                           RB.fromMidRad (BF.zero, M.fromInt 1))
    in
      expectRBMatch ("gammaReal-2.3", 230, SB.gammaReal 256 x23, sp_gamma_2_3);
      expectRBMatch ("rgammaReal-2.3", 230, SB.rgammaReal 256 x23, sp_rgamma_2_3);
      expectRBMatch ("rgammaReal--1.5", 230, SB.rgammaReal 256 (RB.fromRational 256 (q (~3, 2))), sp_rgamma_neg1_5);
      Expect.that ("rgamma-0", RB.isZero (SB.rgammaReal 64 RB.zero));
      Expect.that ("rgamma--3", RB.isZero (SB.rgammaReal 64 (RB.fromInt ~3)));
      expectRBIndet ("gamma-0", SB.gammaReal 64 RB.zero);
      expectRBIndet ("gamma--2", SB.gammaReal 64 (RB.fromInt ~2));
      expectRBIndet ("digamma--1", SB.digammaReal 64 RB.negOne);

      expectRBMatch ("lgammaReal-2.3", 230, SB.lgammaReal 256 x23, sp_lgamma_2_3);
      expectRBMatch ("digammaReal-2.3", 230, SB.digammaReal 256 x23, sp_digamma_2_3);
      expectRBMatch ("polygammaReal-2-2.3", 220, SB.polygammaReal 256 (2, x23), sp_polygamma_2_2_3);
      expectRBMatch ("betaReal", 220, SB.betaReal 256 (x23, x37), sp_beta_2_3_3_7);
      expectRBMatch ("lbetaReal", 220, SB.lbetaReal 256 (x23, x37), sp_lbeta_2_3_3_7);

      Expect.that ("factorial-10", RB.containsInt (SB.factorial 128 10, z 3628800));
      Expect.that ("rising-2.3-5",
        RB.overlaps (SB.risingFactorialReal 256 (x23, 5), RB.fromRational 256 (q (108974943, 100000))));
      Expect.that ("binomial-5.5-3",
        RB.overlaps (SB.binomialReal 256 (RB.fromRational 256 (q (11, 2)), 3), RB.fromRational 256 (q (231, 16))));

      expectRBMatch ("lowerGammaReal", 220, SB.lowerGammaReal 256 (x23, x15), sp_lowerGamma_2_3_1_5);
      expectRBMatch ("upperGammaReal", 220, SB.upperGammaReal 256 (x23, x15), sp_upperGamma_2_3_1_5);
      expectRBMatch ("regGammaP", 220, SB.regGammaP 256 (x23, x15), sp_regGammaP_2_3_1_5);
      expectRBMatch ("regGammaQ", 220, SB.regGammaQ 256 (x23, x15), sp_regGammaQ_2_3_1_5);
      Expect.that ("regGammaP+Q=1",
        RB.containsInt (RB.add 256 (SB.regGammaP 256 (x23, x15), SB.regGammaQ 256 (x23, x15)), z 1));
      expectRBMatch ("regBetaI", 210, SB.regBetaI 256 (x23, x37, x04), sp_regBetaI_2_3_3_7_0_4);
      Expect.that ("regBetaI-sym",
        RB.containsInt
          (RB.add 256 (SB.regBetaI 256 (x23, x37, x04),
                       SB.regBetaI 256 (x37, x23, RB.sub 256 (RB.one, x04))), z 1));
      expectRBMatch ("regBetaI-b-lt-1", 210,
        SB.regBetaI 256 (RB.fromRational 256 (q (1, 2)),
                         RB.fromRational 256 (q (1, 4)),
                         RB.fromRational 256 (q (4, 5))),
        sp_regBetaI_0_5_0_25_0_8);

      expectCBMatch ("gammaComplex", 220, SB.gammaComplex 256 z13, sp_gammaC_re, sp_gammaC_im);
      expectCBMatch ("rgammaComplex", 220, SB.rgammaComplex 256 z13, sp_rgammaC_re, sp_rgammaC_im);
      Expect.that ("rgammaComplex--2", CB.isZero (SB.rgammaComplex 64 (CB.fromInt ~2)));
      expectCBMatch ("lgammaComplex", 220, SB.lgammaComplex 256 z13, sp_lgammaC_re, sp_lgammaC_im);
      expectCBMatch ("digammaComplex", 220, SB.digammaComplex 256 z13, sp_digammaC_re, sp_digammaC_im);
      expectCBMatch ("polygammaComplex-2", 210, SB.polygammaComplex 256 (2, z13), sp_polygammaC_2_re, sp_polygammaC_2_im);
      expectCBMatch ("betaComplex", 210, SB.betaComplex 256 (aC, bC), sp_betaC_re, sp_betaC_im);
      Expect.that ("risingComplex-4",
        CB.overlaps (SB.risingFactorialComplex 256 (z13, 4),
                     CB.fromRationalPair 256 (q (143321, 10000), q (53312, 1000))));
      expectCBMatch ("lowerGammaComplex", 210, SB.lowerGammaComplex 256 (sC, z13), sp_lowerGammaC_re, sp_lowerGammaC_im);
      expectCBMatch ("upperGammaComplex", 210, SB.upperGammaComplex 256 (sC, z13), sp_upperGammaC_re, sp_upperGammaC_im);

      (* Reflection identity Gamma(z) * Gamma(1-z) = pi / sin(pi*z) *)
      Expect.that ("gamma-reflection",
        let
          val lhs = CB.mul 256 (SB.gammaComplex 256 z13, SB.gammaComplex 256 (CB.sub 256 (CB.one, z13)))
          val rhs = CB.divide 256 (CB.fromRealBall (RC.pi 256), CE.sinPi 256 z13)
        in
          CB.overlaps (lhs, rhs)
        end);

      (* Branch cut on lgammaComplex (-inf, 0]: Im(-1.5+0.5i) ~ -5.926, Im(-1.5-0.5i) ~ +5.926 *)
      Expect.that ("lgamma-cut-up-neg", RB.provablyLt (CB.im (SB.lgammaComplex 128 lgUp), RB.fromInt ~5));
      Expect.that ("lgamma-cut-dn-pos", RB.provablyGt (CB.im (SB.lgammaComplex 128 lgDn), RB.fromInt 5));
      let val bc = SB.lgammaComplex 128 lgCut
      in
        Expect.that ("lgamma-cut-widens-up", CB.contains (bc, SB.lgammaComplex 128 lgUp));
        Expect.that ("lgamma-cut-widens-dn", CB.contains (bc, SB.lgammaComplex 128 lgDn))
      end;

      (* Regressions: risingFactorial near pole, negative-s upperGamma in LHP, regGamma at (0, [0,0.1]), regBetaI a>>b *)
      let
        val xNearNeg = RB.add 384 (RB.fromInt ~2001, RB.fromBigFloat (BF.from2Exp (z ~300)))
        val rfNear = SB.risingFactorialReal 64 (xNearNeg, 2001)
        val rfNegExact = SB.risingFactorialReal 64 (RB.fromInt ~2001, 2001)
        val negFactStr =
          "-6.6358664599937171155919621545332244006005155334196665695384428095578219388910724562294673495032491710306010823539289405262542771964800288606e+5738"
        val ugNeg = SB.upperGammaComplex 128
          (CB.fromRationalPair 128 (q (~21, 2), R.zero), CB.fromRationalPair 128 (q (~80, 1), q (40, 1)))
        val xZeroPos = RB.fromInterval 64 (BF.zero, BF.fromRational (64, BF.ToPosInf, q (1, 10)))
        val betaHigh = SB.regBetaI 128 (RB.fromInt 1000, RB.one, RB.fromRational 256 (q (3, 5)))
        val betaHighRef = RB.powInt 256 (RB.fromRational 256 (q (3, 5)), z 1000)
        val xSplitStraddle = RB.fromInterval 128 (BF.fromRational (128, BF.ToNegInf, q (2, 5)),
                                                  BF.fromRational (128, BF.ToPosInf, q (3, 5)))
        val betaStraddle = SB.regBetaI 128 (RB.fromInt 2, RB.fromInt 3, xSplitStraddle)
      in
        expectRBMatch ("risingFactorial-near-neg-int-n2001", 50, rfNear, negFactStr);
        expectRBMatch ("risingFactorial-exact-neg-int-n2001", 50, rfNegExact, negFactStr);
        expectCBMatch ("upperGammaComplex-neg-s-LHP", 100, ugNeg,
          "-99241025985.044845110896385387617558603570417158144433645765884805636755615676749073142468874806605152447576613232463999717632148788548778022",
          "-2253718167147.3454235799147318868558517961491465983144938735348262055651329671540223530301823647167706423031600072102885540389439070112229686");
        expectRBIndet ("regGammaP-0-[0,0.1]", SB.regGammaP 64 (RB.zero, xZeroPos));
        expectRBIndet ("regGammaQ-0-[0,0.1]", SB.regGammaQ 64 (RB.zero, xZeroPos));
        Expect.that ("regBetaI-a>>b-finite", RB.isFinite betaHigh);
        Expect.that ("regBetaI-a>>b-acc", RB.relAccuracyBits betaHigh >= 110);
        Expect.that ("regBetaI-a>>b-overlaps", RB.overlaps (betaHigh, betaHighRef));
        Expect.that ("regBetaI-straddle-finite", RB.isFinite betaStraddle);
        Expect.that ("regBetaI-straddle-contains-0.4",
          RB.contains (betaStraddle, SB.regBetaI 128 (RB.fromInt 2, RB.fromInt 3, RB.fromRational 128 (q (2, 5)))));
        Expect.that ("regBetaI-straddle-contains-0.6",
          RB.contains (betaStraddle, SB.regBetaI 128 (RB.fromInt 2, RB.fromInt 3, RB.fromRational 128 (q (3, 5)))))
      end
    end

  (* ---- 3. Error, Fresnel, Exponential and Trigonometric Integrals ---- *)
  fun testErfFresnelExpTrigInt () =
    let
      val sp_erf_1_2 = "0.91031397822963538023840577571537367722789705596902714524350265592775754704528907618639338670705500019251446950612712561366547020284812227418"
      val sp_erfc_1_2 = "0.08968602177036461976159422428462632277210294403097285475649734407224245295471092381360661329294499980748553049387287438633452979715187772582"
      val sp_erfc_10 = "0.0000000000000000000000000000000000000000000020884875837625447570007862949577886115608181193211637270122137139381746958334402906107663842857235539815259392365240398623421150209194114524"
      val sp_erfi_1_2 = "2.4159129708991164965438876523857768510970689003402902600415040346225017533242424252655673561067069745526739615973063621957856146779281846904"
      val sp_erfinv_0_6 = "0.59511608144999485001930036016810825343961688627984840971461256920220718398966690252170051190257384765589618340432501126895665309735850397859"
      val sp_erfcinv_0_3 = "0.73286907795921685221881746105801553557176747076776038560540815621860143947839967984705635046427622970687314974016165680496638477583255690773"
      val sp_fresnelS_1_7 = "0.54919594032156850104799581556260784854400354901333433139670302970093340401320018029796977391306465245751314960408964572271901945694159707818"
      val sp_fresnelC_1_7 = "0.3238268760039002537430817408643231531092796999587043915973614543913914448238632333187017538886981402557905207329423472685299434001256357408"
      val sp_expIntEi_2_3 = "6.1543807913335074307310874067931370998582612888793635230947764121117860406083469023782357395602375325608848555216017828719981280873882404173"
      val sp_expIntEi_neg2_3 = "-0.032502267171621586462183050933944661220683324570558228092059699776465151799852071013966171629530459414706431871910183841284660961435420666566"
      val sp_logIntLi_2_5 = "1.6672946675063239513596859709445379872571570486480502098687809134741439897517461073171713162701989945491944544941707990064744648719425882542"
      val sp_sinIntSi_2_3 = "1.7222074818055033923292676550059910101001864213431314750477235506995960982732618273470383096930504316306897304753436655817706312847368066025"
      val sp_cosIntCi_2_3 = "0.3471756175403162244417629268631152808341926875816451154987041260216051214878386903767714360218628866782861147388002531164559625419489209382"
      val sp_sinhIntShi_2_3 = "3.0934415292525645085966352288635408805394723067249608755934180559441255962040994866961009555948839959877956436967559833566413945244118305419"
      val sp_coshIntChi_2_3 = "3.0609392620809429221344521779295962193187889821544026475013583561676604444042474156821347839653535365730892118248457995153567335629764098753"

      val sp_erfC_re = "1.0934586363088291715135226273994610570400313962208269355182399198679468870269839794021217510073307379783901438147924230496621608370704387948"
      val sp_erfC_im = "0.068574557161884647888727056967876516281013040122409706096107890662879464646771367543032504546076493476218515895074078165003909213838807955744"
      val sp_erfcC_re = "-0.093458636308829171513522627399461057040031396220826935518239919867946887026983979402121751007330737978390143814792423049662160837070438794837"
      val sp_erfcC_im = "-0.068574557161884647888727056967876516281013040122409706096107890662879464646771367543032504546076493476218515895074078165003909213838807955744"
      val sp_erfiC_re = "0.2562332847934166565615889948173708978849804762757224021572248368804056272278953406955650617130511313225536837133009396661526571755119482592"
      val sp_erfiC_im = "2.0268628821738786346809264807094418150559412563738651545900953680185500095554459702389969689074060459553440569230767497644178794180350514776"
      val sp_e1C_re = "0.044016720153575457252584183174844543157716190999945261900082665295693133552498981178629200226489205610456042659830287434400437703012764199949"
      val sp_e1C_im = "-0.11489568625332837007881203424085557209962489804425192850195868805835311431466643881081790765106435160723172600612893968123497249424173209855"
      val sp_enC_3_re = "0.035918145797820343240159949440056416248781784966209221055321224483232507737993120132352711832759697973867451014926463828273474595492810565144"
      val sp_enC_3_im = "-0.061167386555655222557060297297396943320009017701493597087237461351475858520102629270389430576578325379827284632888384380665036005639313989016"

      val x12 = RB.fromRational 256 (q (6, 5))
      val x06 = RB.fromRational 256 (q (3, 5))
      val x03 = RB.fromRational 256 (q (3, 10))
      val x17 = RB.fromRational 256 (q (17, 10))
      val x23 = RB.fromRational 256 (q (23, 10))
      val x25 = RB.fromRational 256 (q (5, 2))
      val z13 = CB.fromRationalPair 256 (q (13, 10), q (4, 5))

      (* Branch cut on expIntE1 (-inf, 0]: at -2 +/- 1e-10i *)
      val eps = RB.fromBigFloat (BF.from2Exp (z ~33))
      val e1Up = CB.rect (RB.fromInt ~2, eps)
      val e1Dn = CB.rect (RB.fromInt ~2, RB.neg eps)
      val tenth = M.fromReal 0.1
      val e1Cut = CB.rect (RB.fromMidRad (BF.fromInt ~2, tenth), RB.fromMidRad (BF.zero, tenth))
    in
      expectRBMatch ("erfReal-1.2", 230, SB.erfReal 256 x12, sp_erf_1_2);
      expectRBMatch ("erfcReal-1.2", 220, SB.erfcReal 256 x12, sp_erfc_1_2);
      expectRBMatch ("erfcReal-10-tail", 180, SB.erfcReal 256 (RB.fromInt 10), sp_erfc_10);
      expectRBMatch ("erfiReal-1.2", 230, SB.erfiReal 256 x12, sp_erfi_1_2);
      expectRBMatch ("erfinv-0.6", 200, SB.erfinv 256 x06, sp_erfinv_0_6);
      expectRBMatch ("erfcinv-0.3", 200, SB.erfcinv 256 x03, sp_erfcinv_0_3);
      Expect.that ("erf(erfinv(0.6))=0.6", RB.overlaps (SB.erfReal 256 (SB.erfinv 256 x06), x06));
      Expect.that ("erfc(erfcinv(0.3))=0.3", RB.overlaps (SB.erfcReal 256 (SB.erfcinv 256 x03), x03));
      expectRBIndet ("erfinv-1", SB.erfinv 64 RB.one);
      expectRBIndet ("erfcinv-0", SB.erfcinv 64 RB.zero);

      expectCBMatch ("erfComplex", 220, SB.erfComplex 256 z13, sp_erfC_re, sp_erfC_im);
      expectCBMatch ("erfcComplex", 210, SB.erfcComplex 256 z13, sp_erfcC_re, sp_erfcC_im);
      expectCBMatch ("erfiComplex", 220, SB.erfiComplex 256 z13, sp_erfiC_re, sp_erfiC_im);

      expectRBMatch ("fresnelS-1.7", 220, SB.fresnelS 256 x17, sp_fresnelS_1_7);
      expectRBMatch ("fresnelC-1.7", 220, SB.fresnelC 256 x17, sp_fresnelC_1_7);

      expectRBMatch ("expIntEi-2.3", 220, SB.expIntEi 256 x23, sp_expIntEi_2_3);
      expectRBMatch ("expIntEi--2.3", 210, SB.expIntEi 256 (RB.neg x23), sp_expIntEi_neg2_3);
      expectRBMatch ("logIntLi-2.5", 220, SB.logIntLi 256 x25, sp_logIntLi_2_5);
      expectRBIndet ("logIntLi-1", SB.logIntLi 64 RB.one);

      expectRBMatch ("sinIntSi-2.3", 220, SB.sinIntSi 256 x23, sp_sinIntSi_2_3);
      expectRBMatch ("cosIntCi-2.3", 220, SB.cosIntCi 256 x23, sp_cosIntCi_2_3);
      expectRBIndet ("cosIntCi-0", SB.cosIntCi 64 RB.zero);
      expectRBMatch ("sinhIntShi-2.3", 220, SB.sinhIntShi 256 x23, sp_sinhIntShi_2_3);
      expectRBMatch ("coshIntChi-2.3", 220, SB.coshIntChi 256 x23, sp_coshIntChi_2_3);
      expectRBIndet ("coshIntChi-0", SB.coshIntChi 64 RB.zero);

      expectCBMatch ("expIntE1", 210, SB.expIntE1 256 z13, sp_e1C_re, sp_e1C_im);
      expectCBMatch ("expIntEn-3", 210, SB.expIntEn 256 (3, z13), sp_enC_3_re, sp_enC_3_im);
      Expect.that ("E1-cut-up-im<-3", RB.provablyLt (CB.im (SB.expIntE1 128 e1Up), RB.fromInt ~3));
      Expect.that ("E1-cut-dn-im>3", RB.provablyGt (CB.im (SB.expIntE1 128 e1Dn), RB.fromInt 3));
      let val bc = SB.expIntE1 128 e1Cut
      in
        Expect.that ("E1-cut-widens-up", CB.contains (bc, SB.expIntE1 128 e1Up));
        Expect.that ("E1-cut-widens-dn", CB.contains (bc, SB.expIntE1 128 e1Dn))
      end;
      expectCBIndet ("E1-0", SB.expIntE1 64 CB.zero);

      (* Regressions: erfcinv near 1, fresnel wide ball termination, expIntEn n > 5001 sign, expIntEn near-0 enclosure *)
      let
        val yNear1 = RB.sub 256 (RB.one, RB.fromBigFloat (BF.from2Exp (z ~100)))
        val xWideHuge = RB.fromInterval 64 (BF.one, BF.fromInt 1000)
        val xWideMod = RB.fromInterval 64 (BF.one, BF.fromInt 5)
        val fsHuge = SB.fresnelS 64 xWideHuge
        val fsMod = SB.fresnelS 64 xWideMod
        val enLargeN = SB.expIntEn 128 (5002, CB.fromRationalPair 128 (q (1, 10), R.zero))
        val zHalfBall = CB.rect (RB.fromMidRad (BF.zero, M.fromReal 0.5), RB.zero)
        val enZeroBall = SB.expIntEn 128 (3, zHalfBall)
        val enAtNegHalf = SB.expIntEn 128 (3, CB.fromRationalPair 128 (q (~1, 2), R.zero))
        val enAtPosHalf = SB.expIntEn 128 (3, CB.fromRationalPair 128 (q (1, 2), R.zero))
      in
        expectRBMatch ("erfcinv-near-1", 110, SB.erfcinv 128 yNear1,
          "0.00000000000000000000000000000069910977464389683419201798423147154379745049971194430980348329613340747862732015429690421887818899000672850424148058938358454010757760017032");
        Expect.that ("fresnelS-wide-huge-overlaps-1", RB.overlaps (fsHuge, SB.fresnelS 64 RB.one));
        Expect.that ("fresnelS-wide-mod-finite", RB.isFinite fsMod);
        Expect.that ("fresnelS-wide-mod-contains-1", RB.contains (fsMod, SB.fresnelS 64 RB.one));
        Expect.that ("fresnelS-wide-mod-contains-5", RB.contains (fsMod, SB.fresnelS 64 (RB.fromInt 5)));
        expectCBMatch ("expIntEn-5002-0.1", 105, enLargeN,
          "0.00018092767879416096375950021761270131637142816000805863095144569014257083712150602595352165376589282611274954654945925121772717609391978716773",
          "0.0");
        Expect.that ("expIntEn-3-zeroBall-finite", CB.isFinite enZeroBall);
        Expect.that ("expIntEn-3-zeroBall-contains--0.5", CB.contains (enZeroBall, enAtNegHalf));
        Expect.that ("expIntEn-3-zeroBall-contains-0.5", CB.contains (enZeroBall, enAtPosHalf))
      end
    end

  val tests =
    Test.describe "realinf/special_part1"
      [Test.it "bernoulli" testBernoulli,
       Test.it "gamma-beta-incomplete" testGammaBetaFamily,
       Test.it "erf-fresnel-expint-trigint" testErfFresnelExpTrigInt]
end

structure SpecialPart1TestMain = Main (struct val name = "realinf/special_part1" val tests = SpecialPart1Test.tests end)
val () = SpecialPart1TestMain.main ()
