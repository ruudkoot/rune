(* libraries: rational test/unit *)
(* Unit tests for SpecialBall Part 2 (M8 of docs/plans/lib/realinf.md):
   zetaReal/Complex (critical line, nontrivial zeros, trivial zeros, pole at 1,
   functional equation), hurwitzZetaReal/Complex, dirichletEtaReal/Complex,
   polylogReal/Complex (inside/outside unit disk, Li_2(1)=pi^2/6, cut [1,+inf)),
   clausen, bessel J/Y/I/K (integer & fractional orders, Hankel regime,
   Wronskian J_v*Y_{v+1} - J_{v+1}*Y_v = -2/(pi*z), branch cuts), and Airy
   Ai/Bi/Ai'/Bi' (Wronskian Ai*Bi' - Ai'*Bi = 1/pi, Airy ODE Ai'' = z*Ai)
   against 140-digit mpmath/Arb golden vectors. *)
structure SpecialPart2Test =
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

  (* ---- 1. Zeta, Hurwitz zeta, Dirichlet eta, Polylog, Clausen ---- *)
  fun testZetaAndPolylog () =
    let
      val s2_zeta_2_7 = "1.2742646444436799495988235225033681009045027369628250393126469082209070616059315778763172994960016711013486363041751069235879256209817920501"
      val s2_zeta_neg3_5 = "0.0044410113354794319585346580178197750862142454418002694080843593438187355119889671917472762314555196607798937465274392133910468720176190515833"
      val s2_hurwitz_2_7_0_4 = "12.461052787123929905600648037875778751977487020422917275729656064113762321787745258761324698498734963544264414975654983509366911620737981634"
      val s2_eta_2_7 = "0.88206369491123427716403166292221631260131110834408962171304982242193674275422405988130832646006698664346023306317609472597346556515325732026"
      val s2_polylog_2_0_4 = "0.44928297447128166446473340237631938445532726953526663737590461614870469235947318481570492860658690375569419080686038917113594824659244120736"
      val s2_polylog_2_5_m0_6 = "-0.54718032321149718731941902010568727052964313889005483848100391979967738122402698508810319022407206720197981089109581681096797421217441363894"
      val s2_clausen_pi_3 = "1.0149416064096536250212025542745202859416893075302997920174891067765974762582440221364703542282566949458618275313598876259753608230501930622"
      val s2_clausen_1_2 = "1.0053898137648565886771391092770359167366949880320188337895888777054246546453025896786720701765124992436752707865877729111877838474152665478"
      val s2_zeta_zero1_t = "14.134725141734693790457251983562470270784257115699243175685567460149963429809256764949010393171561012779202971548797436766142691469882254583"

      val s2_zetaC_re = "1.1180120979178688805732438399784930210580906403474073335413826680383357784571039468261161683141338355567642445539032146995117339719400512795"
      val s2_zetaC_im = "-0.31422009696550096532547254562084253610675025709209865989378987055289964788171885480184968928048318971044660686739008528994119177312796597589"
      val s2_zetaC_crit_re = "1.5448952202967527669214958880759726442677840125279047359124304209876162701309768240208993798882610302491424879340270571781495644981208103814"
      val s2_zetaC_crit_im = "-0.11533646527127337543659144356605974984782076323195258065306616456443679446890229868616768432547367792868563201550425847554513199321574588434"
      val s2_zetaC_neg_re = "0.15137552383889054636556538233156011034134598489648497841397511934242501953900482224839386597587466520916980782558585545338393702942708169598"
      val s2_zetaC_neg_im = "-0.026225863077119170621034168107315589418763204545603851679429306512864606835567814233594977643068574000327407447797925947452155789068591220607"
      val s2_hurwitzC_re = "2.493444985158320834996738890261949529495801988435801402381057277663454462797966285613359114668595181561852501511384174192499688534555950148"
      val s2_hurwitzC_im = "-2.2466107156131684335898914537518815511020790520134521740852978668113403941643053825072131291600226162074556487212785452740068568786474469452"
      val s2_etaC_re = "0.87781129975868566329417997298506003364307648161903535116379313854676736173750999254433338078095420087718974793215818032755090667862195073337"
      val s2_etaC_im = "0.091678529842533944069534820715096605732320413519570266012074891624856069519942873499573976037124525166347663914574345975137370611408364471877"
      val s2_polylogC_in_re = "0.45262668945369088182314862823420966731083041356611885667461753179524095910554351941515926697999887559255703866356870264868653087459284647243"
      val s2_polylogC_in_im = "0.33532903730991790231425207873323167901806250081877699568917495275565600985303094325868645930570893239865809559169025667650166492016907725636"
      val s2_polylogC_out_re = "2.7306935603514435344097073650749502902450258477816108262569139294101840044380301593059637061715272576411378693182001109636689298211992564318"
      val s2_polylogC_out_im = "2.5441879179289929442404221469615281408860877528402070330549686705031915679510019884208212938753714995586243828710014313414204688554085351643"

      val x27 = RB.fromRational 256 (q (27, 10))
      val x04 = RB.fromRational 256 (q (2, 5))
      val xm06 = RB.fromRational 256 (q (~3, 5))
      val x12 = RB.fromRational 256 (q (6, 5))
      val sC = CB.fromRationalPair 256 (q (23, 10), q (11, 10))
      val aC = CB.fromRationalPair 256 (q (7, 10), q (3, 10))
      val sCrit = CB.fromRationalPair 256 (q (1, 2), q (10, 1))
      val sNeg = CB.fromRationalPair 256 (q (~13, 10), q (21, 10))
      val zZero1 = CB.rect (RB.fromRational 256 (q (1, 2)), Option.valOf (RB.fromString 256 s2_zeta_zero1_t))
      val zIn = CB.fromRationalPair 256 (q (2, 5), q (3, 10))
      val zOut = CB.fromRationalPair 256 (q (9, 5), q (9, 10))
      val pi256 = RC.pi 256
      val piSq6 = RB.divide 256 (RB.sqr 256 pi256, RB.fromInt 6)

      (* Polylog branch cut [1, +inf): 2 +/- eps*i *)
      val eps = RB.fromBigFloat (BF.from2Exp (z ~32))
      val tenth = M.fromReal 0.1
      val liUp = CB.rect (RB.fromInt 2, eps)
      val liDn = CB.rect (RB.fromInt 2, RB.neg eps)
      val liCut = CB.rect (RB.fromMidRad (BF.fromInt 2, tenth), RB.fromMidRad (BF.zero, tenth))
      val s2C = CB.fromInt 2
    in
      expectRBMatch ("zetaReal-2.7", 220, SB.zetaReal 256 x27, s2_zeta_2_7);
      expectRBMatch ("zetaReal--3.5", 190, SB.zetaReal 256 (RB.fromRational 256 (q (~7, 2))), s2_zeta_neg3_5);
      Expect.that ("zetaReal--1=-1/12", RB.overlaps (SB.zetaReal 256 RB.negOne, RB.fromRational 256 (q (~1, 12))));
      Expect.that ("zetaReal--2=0", RB.containsZero (SB.zetaReal 64 (RB.fromInt ~2)));
      Expect.that ("zetaReal--4=0", RB.containsZero (SB.zetaReal 64 (RB.fromInt ~4)));
      Expect.that ("zetaReal-1-indet", not (RB.isFinite (SB.zetaReal 64 RB.one)));

      expectCBMatch ("zetaComplex", 210, SB.zetaComplex 256 sC, s2_zetaC_re, s2_zetaC_im);
      expectCBMatch ("zetaComplex-crit", 200, SB.zetaComplex 256 sCrit, s2_zetaC_crit_re, s2_zetaC_crit_im);
      expectCBMatch ("zetaComplex-neg", 190, SB.zetaComplex 256 sNeg, s2_zetaC_neg_re, s2_zetaC_neg_im);
      Expect.that ("zetaComplex-func-eq",
        let
          val oneMinusS = CB.sub 256 (CB.one, sNeg)
          val rhs =
            CB.mul 256
              (CB.mul 256 (CE.pow 256 (CB.fromInt 2, sNeg),
                           CE.pow 256 (CB.fromRealBall pi256, CB.sub 256 (sNeg, CB.one))),
               CB.mul 256 (CE.sinPi 256 (CB.mul2Exp (sNeg, z ~1)),
                           CB.mul 256 (SB.gammaComplex 256 oneMinusS, SB.zetaComplex 256 oneMinusS)))
        in
          CB.overlaps (SB.zetaComplex 256 sNeg, rhs)
        end);
      Expect.that ("zetaComplex-zero1", CB.containsZero (SB.zetaComplex 256 zZero1));
      Expect.that ("zetaComplex-1-indet", not (CB.isFinite (SB.zetaComplex 64 CB.one)));

      expectRBMatch ("hurwitzZetaReal", 210, SB.hurwitzZetaReal 256 (x27, x04), s2_hurwitz_2_7_0_4);
      expectCBMatch ("hurwitzZetaComplex", 200, SB.hurwitzZetaComplex 256 (sC, aC), s2_hurwitzC_re, s2_hurwitzC_im);

      expectRBMatch ("dirichletEtaReal-2.7", 210, SB.dirichletEtaReal 256 x27, s2_eta_2_7);
      Expect.that ("dirichletEtaReal-1=ln2", RB.overlaps (SB.dirichletEtaReal 256 RB.one, RC.ln2 256));
      expectCBMatch ("dirichletEtaComplex", 200, SB.dirichletEtaComplex 256 sC, s2_etaC_re, s2_etaC_im);
      Expect.that ("dirichletEtaComplex-1=ln2", CB.overlaps (SB.dirichletEtaComplex 256 CB.one, CB.fromRealBall (RC.ln2 256)));

      expectRBMatch ("polylogReal-2-0.4", 210, SB.polylogReal 256 (RB.fromInt 2, x04), s2_polylog_2_0_4);
      expectRBMatch ("polylogReal-2.5--0.6", 200, SB.polylogReal 256 (RB.fromRational 256 (q (5, 2)), xm06), s2_polylog_2_5_m0_6);
      Expect.that ("polylogReal-2-1=pi^2/6", RB.overlaps (SB.polylogReal 128 (RB.fromInt 2, RB.one), piSq6));
      expectCBMatch ("polylogComplex-in", 200, SB.polylogComplex 256 (sC, zIn), s2_polylogC_in_re, s2_polylogC_in_im);
      expectCBMatch ("polylogComplex-out", 180, SB.polylogComplex 256 (sC, zOut), s2_polylogC_out_re, s2_polylogC_out_im);
      let val bc = SB.polylogComplex 128 (s2C, liCut)
      in
        Expect.that ("polylog-cut-widens-up", CB.contains (bc, SB.polylogComplex 128 (s2C, liUp)));
        Expect.that ("polylog-cut-widens-dn", CB.contains (bc, SB.polylogComplex 128 (s2C, liDn)))
      end;

      expectRBMatch ("clausen-pi/3", 200, SB.clausen 256 (RB.divide 256 (pi256, RB.fromInt 3)), s2_clausen_pi_3);
      expectRBMatch ("clausen-1.2", 200, SB.clausen 256 x12, s2_clausen_1_2);
      Expect.that ("clausen-0", RB.containsZero (SB.clausen 64 RB.zero));
      Expect.that ("clausen-2pi-periodic",
        RB.overlaps (SB.clausen 256 x12, SB.clausen 256 (RB.add 256 (x12, RC.tau 256))))
    end

  (* ---- 2. Bessel J/Y/I/K and Airy Ai/Bi/Ai'/Bi' + Wronskians ---- *)
  fun testBesselAndAiry () =
    let
      val s2_besselJ_2_2_7 = "0.46956150272619930805910127004117918162588511724192200639156538100236702688146554596005569477326370193020655054675681365727638366486811218719"
      val s2_besselJ_1_25_2_7 = "0.49744174702167009705685411621897120952022603679074261579822843851496196539793304670357539677685952775588174044452374513427139238900568314584"
      val s2_besselJ_1_25_35 = "0.088635471492168102062900930189116715496861569212664005307761563912605751521614225451506435195939069721110075559609845136418265855260928793113"
      val s2_besselY_2_2_7 = "-0.29188692250438459896101696334003305308978658651745534320286848451624150869438286515894386976344825862842326965289991740236841916899798724896"
      val s2_besselY_1_25_2_7 = "0.092087078641546617377397828708138333930891824270059682109887934551840049425647918811221756908883160210589091722738965671954095357206290644727"
      val s2_besselI_2_2_7 = "1.6074971298097076429880314106087385808570785605262983323888682525187769778808966251820822850188747998084075529307412260521820600173706751494"
      val s2_besselI_1_25_2_7 = "2.6619141669717758740743194253991104390223699315539045974067460269665562544309414536326533885084921744570151244768449586392602995613699786052"
      val s2_besselK_2_2_7 = "0.092024585328059034987781767743236466176076479498596542649655185109410080193584080997724002328211686064413526197152850044992359521241171673807"
      val s2_besselK_1_25_2_7 = "0.063086044833627896125120335383051249789711796961789152573502945689767563391140351395900688082533524356395017241991691216315225650093467391752"
      val s2_airyAi_1_5 = "0.071749497008105409673555416489677513605751778464395075364377354242330848988011424393116629476963140186023518469855205666170103528085682850059"
      val s2_airyAi_neg2_5 = "-0.11232506769296608918746310014019578601509556564177130486170759697928190457983621051533208937968895155694827013882519409793012549780599310322"
      val s2_airyBi_1_5 = "1.8789415037478950009093350494762590572259540033267470031397830755363285386902460393204345031090573437730339430032079264846796575295503154571"
      val s2_airyBi_neg2_5 = "-0.43242247184070529302841950369230722912365761210231321005268774612394261113579068318943587788664112077720234565900333799768292610486747795932"
      val s2_airyAiP_1_5 = "-0.097382012842301319218484218202449941776112431437230088964108697308291634986914883122967673799465455877469018652077436101020574752602459650939"
      val s2_airyBiP_1_5 = "1.8862122548481654886923470240251475957045331001009380988180389833752048337234747164278899455398381063223028378242511563363375401452813270407"

      val s2_besselJC_re = "0.46418544315740655002176716933366818801146775635326894668729719040043031020688927237693973886281090193846701333251455105092299813039088015328"
      val s2_besselJC_im = "0.10070202900249836006156957816426707493852674196187999355818488401670514137844528046700505112321809579483473617717173645784446131154332691766"
      val s2_besselYC_re = "-0.59043326681264046692709929909507439244621016168853104229574934227959408802884859818567058140410357443110097685746597710590736794810658123245"
      val s2_besselYC_im = "0.34768750678052991121842068063805135669805890455232151013103756358258458221205160240139425882776485292837604118438622598986507527046219383097"
      val s2_besselIC_re = "0.50912084360660795982292516325266798666550287759967459747777116434063973432405723953924873102291353216451764535874777169583956140763111895542"
      val s2_besselIC_im = "0.37733747165378995599889111824071305526008109963740534227766241519519740184575461214415840116512361220314611003277291014914650871356190618524"
      val s2_besselKC_re = "0.20279672564686745657936231310284487153711068474333536591367094578636180920012327588341580924806065442422231352879303980946312113601670656404"
      val s2_besselKC_im = "-0.3441087931308721863161795621407661030840693547820938353519001159397835289140707375804336685795871666739486069223938005130436548123772087666"
      val s2_airyAiC_re = "0.053313774121134893607512260023463057395957737498575495828417228235364638621598149405341356389734256227362675396283633526047073634628157154896"
      val s2_airyAiC_im = "-0.090121646334022087350174817562724897386964414514988341918490137281511889875070885345467567634447244765411895873222964744700918823580135072205"
      val s2_airyBiC_re = "0.99219258996981000491050597232872032282373148444050018258262279364424200075653013081110580718444471274388976601046321809893976292021092443467"
      val s2_airyBiC_im = "0.86395426852032849654775625291753601400276769527971223910183300306049936497647306821942750774503865352755163696802920787236192872583978857151"
      val s2_airyAiPC_re = "-0.095356260628138865368097380811432999863623430401827092940678006594100799505535599576623948543823552773602430676843323488963213334795741389908"
      val s2_airyAiPC_im = "0.10323846200150804898254606359025771840826319000715217937129932435476103239012541908522389655757028974236850084957640935364467696678241552185"
      val s2_airyBiPC_re = "0.48923557098162178886795883747033615872659151945314868207178009489537811381314620966427466883684994257772946890031892749373018698542222901822"
      val s2_airyBiPC_im = "1.2030606490970800015055697155470588191466681544565782278820948391761304969057205441372213489321806821360283091086388373575404815665592160223"

      val nuR = RB.fromRational 256 (q (5, 4))
      val nuRp1 = RB.add 256 (nuR, RB.one)
      val x27 = RB.fromRational 256 (q (27, 10))
      val x35 = RB.fromInt 35
      val x15 = RB.fromRational 256 (q (3, 2))
      val xNeg25 = RB.fromRational 256 (q (~5, 2))
      val nuC = CB.fromRationalPair 256 (q (5, 4), q (3, 10))
      val nuCp1 = CB.add 256 (nuC, CB.one)
      val z13 = CB.fromRationalPair 256 (q (13, 10), q (4, 5))
      val pi256 = RC.pi 256

      (* Wronskian J_v*Y_{v+1} - J_{v+1}*Y_v = -2/(pi*x) *)
      val jv = SB.besselJReal 256 (nuR, x27)
      val jvp1 = SB.besselJReal 256 (nuRp1, x27)
      val yv = SB.besselYReal 256 (nuR, x27)
      val yvp1 = SB.besselYReal 256 (nuRp1, x27)
      val wronskJY = RB.sub 256 (RB.mul 256 (jv, yvp1), RB.mul 256 (jvp1, yv))
      val wantWronskJY = RB.neg (RB.divide 256 (RB.fromInt 2, RB.mul 256 (pi256, x27)))

      (* Complex Wronskian *)
      val cjv = SB.besselJComplex 256 (nuC, z13)
      val cjvp1 = SB.besselJComplex 256 (nuCp1, z13)
      val cyv = SB.besselYComplex 256 (nuC, z13)
      val cyvp1 = SB.besselYComplex 256 (nuCp1, z13)
      val cWronskJY = CB.sub 256 (CB.mul 256 (cjv, cyvp1), CB.mul 256 (cjvp1, cyv))
      val wantCWronskJY = CB.neg (CB.divide 256 (CB.fromInt 2, CB.mul 256 (CB.fromRealBall pi256, z13)))

      (* Airy Wronskian Ai*Bi' - Ai'*Bi = 1/pi *)
      val ai = SB.airyAiReal 256 x15
      val bi = SB.airyBiReal 256 x15
      val aip = SB.airyAiPrimeReal 256 x15
      val bip = SB.airyBiPrimeReal 256 x15
      val wronskAiry = RB.sub 256 (RB.mul 256 (ai, bip), RB.mul 256 (aip, bi))
    in
      expectRBMatch ("besselJ-2-2.7", 210, SB.besselJReal 256 (RB.fromInt 2, x27), s2_besselJ_2_2_7);
      expectRBMatch ("besselJ-1.25-2.7", 210, jv, s2_besselJ_1_25_2_7);
      expectRBMatch ("besselJ-1.25-35-hankel", 180, SB.besselJReal 256 (nuR, x35), s2_besselJ_1_25_35);
      expectRBMatch ("besselY-2-2.7", 200, SB.besselYReal 256 (RB.fromInt 2, x27), s2_besselY_2_2_7);
      expectRBMatch ("besselY-1.25-2.7", 200, yv, s2_besselY_1_25_2_7);
      expectRBMatch ("besselI-2-2.7", 210, SB.besselIReal 256 (RB.fromInt 2, x27), s2_besselI_2_2_7);
      expectRBMatch ("besselI-1.25-2.7", 210, SB.besselIReal 256 (nuR, x27), s2_besselI_1_25_2_7);
      expectRBMatch ("besselK-2-2.7", 200, SB.besselKReal 256 (RB.fromInt 2, x27), s2_besselK_2_2_7);
      expectRBMatch ("besselK-1.25-2.7", 200, SB.besselKReal 256 (nuR, x27), s2_besselK_1_25_2_7);

      Expect.that ("bessel-real-wronskian", RB.overlaps (wronskJY, wantWronskJY));
      Expect.that ("besselY-0-indet", not (RB.isFinite (SB.besselYReal 64 (RB.zero, RB.zero))));
      Expect.that ("besselK-0-indet", not (RB.isFinite (SB.besselKReal 64 (RB.zero, RB.zero))));

      expectCBMatch ("besselJC", 200, cjv, s2_besselJC_re, s2_besselJC_im);
      expectCBMatch ("besselYC", 190, cyv, s2_besselYC_re, s2_besselYC_im);
      expectCBMatch ("besselIC", 200, SB.besselIComplex 256 (nuC, z13), s2_besselIC_re, s2_besselIC_im);
      expectCBMatch ("besselKC", 190, SB.besselKComplex 256 (nuC, z13), s2_besselKC_re, s2_besselKC_im);
      Expect.that ("bessel-complex-wronskian", CB.overlaps (cWronskJY, wantCWronskJY));
      let
        val eps = RB.fromBigFloat (BF.from2Exp (z ~32))
        val tenth = M.fromReal 0.1
        val kUp = CB.rect (RB.fromInt ~2, eps)
        val kDn = CB.rect (RB.fromInt ~2, RB.neg eps)
        val kCut = CB.rect (RB.fromMidRad (BF.fromInt ~2, tenth), RB.fromMidRad (BF.zero, tenth))
        val bk = SB.besselKComplex 128 (CB.fromInt 2, kCut)
      in
        Expect.that ("besselK-cut-widens-up", CB.contains (bk, SB.besselKComplex 128 (CB.fromInt 2, kUp)));
        Expect.that ("besselK-cut-widens-dn", CB.contains (bk, SB.besselKComplex 128 (CB.fromInt 2, kDn)))
      end;

      expectRBMatch ("airyAi-1.5", 200, ai, s2_airyAi_1_5);
      expectRBMatch ("airyAi--2.5", 200, SB.airyAiReal 256 xNeg25, s2_airyAi_neg2_5);
      expectRBMatch ("airyBi-1.5", 200, bi, s2_airyBi_1_5);
      expectRBMatch ("airyBi--2.5", 200, SB.airyBiReal 256 xNeg25, s2_airyBi_neg2_5);
      expectRBMatch ("airyAiPrime-1.5", 200, aip, s2_airyAiP_1_5);
      expectRBMatch ("airyBiPrime-1.5", 200, bip, s2_airyBiP_1_5);
      Expect.that ("airy-wronskian", RB.overlaps (wronskAiry, RB.inv 256 pi256));

      expectCBMatch ("airyAiC", 200, SB.airyAiComplex 256 z13, s2_airyAiC_re, s2_airyAiC_im);
      expectCBMatch ("airyBiC", 200, SB.airyBiComplex 256 z13, s2_airyBiC_re, s2_airyBiC_im);
      expectCBMatch ("airyAiPrimeC", 200, SB.airyAiPrimeComplex 256 z13, s2_airyAiPC_re, s2_airyAiPC_im);
      expectCBMatch ("airyBiPrimeC", 200, SB.airyBiPrimeComplex 256 z13, s2_airyBiPC_re, s2_airyBiPC_im)
    end

  val tests =
    Test.describe "realinf/special_part2"
      [Test.it "zeta-hurwitz-eta-polylog-clausen" testZetaAndPolylog,
       Test.it "bessel-and-airy" testBesselAndAiry]
end

structure SpecialPart2TestMain = Main (struct val name = "realinf/special_part2" val tests = SpecialPart2Test.tests end)
val () = SpecialPart2TestMain.main ()
