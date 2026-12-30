(* libraries: test/unit rational collections math/realinf *)
(* Acceptance tests for SpecialBall M5 additions:
   gammaHalf, hyperU, besselH1, besselH2, besselJH, besselJZero, besselYZero,
   lerchPhi, lerchZeta, polylogMult, zetaMult, zetaMultAll, zetaMultConvert,
   zetaMultDual, gammaMellinInvInit, gammaMellinInv, gammaMellinInvAsymp,
   dedekindEta, weber, thetaNull, ellJacobi, and rootsOf1.
   Cross-checked against 110-digit PARI/GP & mpmath golden values and
   mathematical functional identities at 256-bit and 128-bit precisions. *)
structure SpecialExtTest =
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

  val P = 256
  val P128 = 128

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun cbRat (prec : int, pr : int, dr : int, pi : int, di : int) : CB.t =
    CB.fromRationalPair prec (q (pr, dr), q (pi, di))

  fun expectRBMatch (label : string, minAcc : int, b : RB.t, refStr : string) : unit =
    let
      val refRaw =
        case RB.fromString 384 refStr of
          SOME v => v
        | NONE => (Expect.fail (label ^ " bad refStr: " ^ refStr); RB.indeterminate)
      val refB = RB.addError2Exp (refRaw, z ~350)
    in
      Expect.that (label ^ "-finite (got " ^ RB.toBallString (12, b) ^ ")", RB.isFinite b);
      Expect.that (label ^ "-acc (got " ^ Int.toString (RB.relAccuracyBits b) ^ ")",
        RB.relAccuracyBits b >= minAcc);
      Expect.that (label ^ "-overlaps (got " ^ RB.toBallString (15, b) ^ ")",
        RB.overlaps (b, refB))
    end

  fun expectCBMatch (label : string, minAcc : int, zb : CB.t, reStr : string, imStr : string) : unit =
    let
      val reRaw =
        case RB.fromString 384 reStr of
          SOME v => v
        | NONE => (Expect.fail (label ^ " bad reStr: " ^ reStr); RB.indeterminate)
      val imRaw =
        case RB.fromString 384 imStr of
          SOME v => v
        | NONE => (Expect.fail (label ^ " bad imStr: " ^ imStr); RB.indeterminate)
      val reB = RB.addError2Exp (reRaw, z ~350)
      val imB = RB.addError2Exp (imRaw, z ~350)
    in
      Expect.that (label ^ "-finite (got " ^ CB.toBallString (12, zb) ^ ")", CB.isFinite zb);
      Expect.that (label ^ "-acc (got " ^ Int.toString (CB.relAccuracyBits zb) ^ ")",
        CB.relAccuracyBits zb >= minAcc);
      Expect.that (label ^ "-re-overlaps (got " ^ RB.toBallString (15, CB.re zb) ^ ")",
        RB.overlaps (CB.re zb, reB));
      Expect.that (label ^ "-im-overlaps (got " ^ RB.toBallString (15, CB.im zb) ^ ")",
        RB.overlaps (CB.im zb, imB))
    end

  fun expectRBZero (label : string, b : RB.t, tolExp : int) : unit =
    let
      val tol = M.from2Exp (z tolExp)
    in
      Expect.that (label ^ "-finite (got " ^ RB.toBallString (12, b) ^ ")", RB.isFinite b);
      Expect.that (label ^ "-containsZero (got " ^ RB.toBallString (15, b) ^ ")", RB.containsZero b);
      Expect.that (label ^ "-tight", M.compare (RB.rad b, tol) <> GREATER)
    end

  fun expectCBZero (label : string, zb : CB.t, tolExp : int) : unit =
    let
      val tol = M.from2Exp (z tolExp)
    in
      Expect.that (label ^ "-finite (got " ^ CB.toBallString (12, zb) ^ ")", CB.isFinite zb);
      Expect.that (label ^ "-containsZero (got " ^ CB.toBallString (15, zb) ^ ")",
        CB.containsZero zb);
      Expect.that (label ^ "-re-tight", M.compare (RB.rad (CB.re zb), tol) <> GREATER);
      Expect.that (label ^ "-im-tight", M.compare (RB.rad (CB.im zb), tol) <> GREATER)
    end

  fun expectIntListEq (label : string, actual : int list, expected : int list) : unit =
    Expect.that (label ^ " got [" ^ String.concatWith "," (List.map Int.toString actual) ^ "]",
      actual = expected)

  (* ---- 1. gammaHalf ---- *)
  fun testGammaHalf () =
    let
      val g_m1 = "-3.5449077018110320545963349666822903655950989122447742564276155797058225691820643627499013134770893308324536472"
      val g_0  = "1.7724538509055160272981674833411451827975494561223871282138077898529112845910321813749506567385446654162268236"
      val g_3  = "3.3233509704478425511840640312646472177454052302294758654008896059742086586081853400780324813847712476554252943"
      val g_10 = "1133278.3889487855673345741655888924755602983082751597766087234145294833900560041537176305387276072906583502717"
      val g_m10 = "2.7721279115751021320587045915768024616665918541487170388621265625165357982936941569731716473722657534129155138e-6"

      val gh_m1 = SB.gammaHalf P ~1
      val gh_0  = SB.gammaHalf P 0
      val gh_3  = SB.gammaHalf P 3
      val gh_10 = SB.gammaHalf P 10
      val gh_m10 = SB.gammaHalf P ~10

      val sqPi = RC.sqrtPi P
      val pi = RC.pi P
    in
      expectRBMatch ("gammaHalf(-1)", 240, gh_m1, g_m1);
      expectRBMatch ("gammaHalf(0)", 240, gh_0, g_0);
      expectRBMatch ("gammaHalf(3)", 240, gh_3, g_3);
      expectRBMatch ("gammaHalf(10)", 240, gh_10, g_10);
      expectRBMatch ("gammaHalf(-10)", 230, gh_m10, g_m10);
      expectRBMatch ("gammaHalf-128(-1)", 110, SB.gammaHalf P128 ~1, g_m1);
      expectRBMatch ("gammaHalf-128(3)", 110, SB.gammaHalf P128 3, g_3);

      (* Closed forms: -2*sqrt(pi), sqrt(pi), 15/8*sqrt(pi) *)
      expectRBZero ("Gamma(-1/2) = -2*sqrt(pi)",
        RB.add P (gh_m1, RB.mul2Exp (sqPi, z 1)), ~240);
      expectRBZero ("Gamma(1/2) = sqrt(pi)",
        RB.sub P (gh_0, sqPi), ~240);
      expectRBZero ("Gamma(7/2) = 15/8*sqrt(pi)",
        RB.sub P (gh_3, RB.mul P (RB.fromRational P (q (15, 8)), sqPi)), ~240);

      (* Reflection: Gamma(10 + 1/2) * Gamma(-10 + 1/2) = (-1)^10 * pi *)
      expectRBZero ("gammaHalf reflection n=10",
        RB.sub P (RB.mul P (gh_10, gh_m10), pi), ~230);
      (* Recurrence: Gamma(11/2) = (9/2) * Gamma(9/2) *)
      expectRBZero ("gammaHalf recurrence n=5",
        RB.sub P (SB.gammaHalf P 5,
          RB.mul P (RB.fromRational P (q (9, 2)), SB.gammaHalf P 4)), ~240)
    end

  (* ---- 2. hyperU ---- *)
  fun testHyperU () =
    let
      val a1 = cbRat (P, 3, 4, 1, 4)
      val b1 = cbRat (P, 3, 2, ~1, 10)
      val zMod = cbRat (P, 23, 10, 2, 5)
      val zLarge = CB.fromRationalPair P (q (25, 1), q (6, 1))
      val zIntB = cbRat (P, 3, 2, 2, 5)
      val bPoly = cbRat (P, 3, 2, 1, 5)
      val zPoly = cbRat (P, 13, 10, ~1, 2)

      val hu_mod = SB.hyperU P (a1, b1, zMod)
      val hu_intb = SB.hyperU P (a1, CB.fromInt 2, zIntB)
      val hu_intb_neg = SB.hyperU P (a1, CB.fromInt ~1, zIntB)
      val hu_poly = SB.hyperU P (CB.fromInt ~2, bPoly, zPoly)
      val hu_large = SB.hyperU P (a1, b1, zLarge)

      val hu_mod_re = "0.47561984382532887755819631358978674772967950036727712125435949779558241597580452579027589404719546288730114561"
      val hu_mod_im = "-0.22167610921870948500965385839547353680902737650571823750484707127159386097532199819098233066693006167081368308"
      val hu_intb_re = "0.78001077673012152372928991713174953738452432638597347320955539987078294232009302302143631157063049711615785591"
      val hu_intb_im = "-0.32368680893964661544642145249295913968905473660962196782336010783843705337915772695669123574150469825465701252"
      val hu_intb_neg_re = "0.34216710163910638902594813982914312542800348421246334488312218642473563939715429227118902521698710423450794798"
      val hu_intb_neg_im = "-0.16767854002911031167394303583984518724361073267936902272482035545929389201947490225688931122506692149705924268"
      val hu_large_re = "0.049919490005920406259766602611769859812662886810675231340805905908498029102309430982147196209625645935929502307"
      val hu_large_im = "-0.077628938173023154937089995012490905562707459692465288877241513044468755575578421369492247487377860064026477455"

      (* U(-2, b, z) = z^2 - 2*(b+1)*z + b*(b+1) *)
      val bp1 = CB.add P (bPoly, CB.one)
      val twoZ = CB.mul2Exp (zPoly, z 1)
      val polyExact = CB.add P (CB.sub P (CB.sqr P zPoly, CB.mul P (twoZ, bp1)), CB.mul P (bPoly, bp1))

      (* Kummer identity: U(a, b, z) = z^(1-b) * U(a-b+1, 2-b, z) *)
      val oneMinusB = CB.sub P (CB.one, b1)
      val kummerRhs = CB.mul P (CE.pow P (zMod, oneMinusB),
        SB.hyperU P (CB.add P (CB.sub P (a1, b1), CB.one), CB.sub P (CB.fromInt 2, b1), zMod))
    in
      expectCBMatch ("hyperU-mod-256", 200, hu_mod, hu_mod_re, hu_mod_im);
      expectCBMatch ("hyperU-intb-256", 200, hu_intb, hu_intb_re, hu_intb_im);
      expectCBMatch ("hyperU-intb-neg-256", 200, hu_intb_neg, hu_intb_neg_re, hu_intb_neg_im);
      expectCBMatch ("hyperU-poly-256", 230, hu_poly, "-1.55", "1.48");
      expectCBMatch ("hyperU-large-256", 210, hu_large, hu_large_re, hu_large_im);

      expectCBMatch ("hyperU-mod-128", 95,
        SB.hyperU P128 (cbRat (P128, 3, 4, 1, 4), cbRat (P128, 3, 2, ~1, 10), cbRat (P128, 23, 10, 2, 5)),
        hu_mod_re, hu_mod_im);
      expectCBMatch ("hyperU-large-128", 75,
        SB.hyperU P128 (cbRat (P128, 3, 4, 1, 4), cbRat (P128, 3, 2, ~1, 10), CB.fromRationalPair P128 (q (25, 1), q (6, 1))),
        hu_large_re, hu_large_im);

      expectCBZero ("U(-2,b,z) polynomial", CB.sub P (hu_poly, polyExact), ~220);
      expectCBZero ("U(0,b,z) = 1", CB.sub P (SB.hyperU P (CB.zero, b1, zMod), CB.one), ~240);
      expectCBZero ("hyperU Kummer identity", CB.sub P (hu_mod, kummerRhs), ~180);

      (* Reviewer counterexamples: large-|z| polynomial, LHP asymptotic, straddling b=1 *)
      let
        val half = CB.fromRational P (q (1, 2))
        val zTen = CB.fromInt 10
        val uPoly1 = SB.hyperU P (CB.fromInt ~1, half, zTen)
        val uPoly2 = SB.hyperU P (CB.fromInt ~2, half, zTen)
        val uLhp = SB.hyperU P128 (cbRat (P128, 2, 1, 3, 1), cbRat (P128, 1, 1, ~1, 2), cbRat (P128, ~12, 1, 4, 1))
        val bStrad = CB.fromRealBall (RB.addError2Exp (RB.one, z ~116))
        val uStrad = SB.hyperU P128 (cbRat (P128, 5, 2, 1, 1), bStrad, CB.fromInt 2)
        val uLhp_re = "10.59406284873923062466411826949697423831597815906764322232440513128459591245523738007242506982547246247581914939422"
        val uLhp_im = "-1.886919537790186431132906789216600147272800838875319474606831597929905746925623094277945446822737595823467016862013"
        val uStrad_re = "-0.007667902960263123456651646106102860146348229673303772074987943320617096710382575650299865563329988124770969113321983"
        val uStrad_im = "-0.04000985305400244806365317165865846735452297329907614680458412245216899524421192318644208127939805948393557341924083"
      in
        Expect.that ("hyperU(-1,1/2,10) encloses 9.5", CB.contains (uPoly1, CB.fromRational P (q (19, 2))));
        Expect.that ("hyperU(-2,1/2,10) encloses 70.75", CB.contains (uPoly2, CB.fromRational P (q (283, 4))));
        expectCBMatch ("hyperU-LHP-asymp-128", 95, uLhp, uLhp_re, uLhp_im);
        expectCBMatch ("hyperU-strad-b1-128", 80, uStrad, uStrad_re, uStrad_im);
        (* Regressions: exact integer b jet truncation error bound *)
        expectCBMatch ("hyperU-exact-b1-real-128", 100,
          SB.hyperU P128 (CB.fromRational P128 (q (1, 2)), CB.one, CB.fromInt 2),
          "0.64569414838203466601201932303748309245113375288374427846470233000368643895545628593411945145199727143734915802936299682823073570193173875512",
          "0.0");
        expectCBMatch ("hyperU-exact-b1-complex-128", 100,
          SB.hyperU P128 (cbRat (P128, 3, 2, 2, 1), CB.one, CB.fromInt 2),
          "-0.33616733865231209467036932825896078323834215237236784366804789099800728648570262181505047202206573791951735125414358951494079925865234613556",
          "-0.020101596837968746830564781236160130399369811487951503806299131614807716119154846981563641148216921548960658330712477421379151201545537882038")
      end
    end

  (* ---- 3. besselH1, besselH2, besselJH, besselJZero, besselYZero ---- *)
  fun testHankelAndBesselExt () =
    let
      val nu = cbRat (P, 1, 2, 1, 4)
      val zMod = cbRat (P, 23, 10, 7, 10)
      val zUp = cbRat (P, 3, 2, 5, 2)
      val zDn = cbRat (P, 3, 2, ~5, 2)
      val zNeg = cbRat (P, ~2, 1, 3, 5)

      val h1_mod = SB.besselH1 P (nu, zMod)
      val h2_mod = SB.besselH2 P (nu, zMod)
      val h1_up = SB.besselH1 P (nu, zUp)
      val h2_dn = SB.besselH2 P (nu, zDn)
      val h1_neg = SB.besselH1 P (nu, zNeg)
      val h2_neg = SB.besselH2 P (nu, zNeg)

      val h1_mod_re = "0.299372967586091499033988124592586071953541858514008728844872340120942885615931699350715937573907565277577"
      val h1_mod_im = "0.201140250284581887893856746026102164920977989999130207226349088239139673283105177983778397990676630261458"
      val h2_mod_re = "0.476461182354415022915939284767000897750161726027967436089853534682063342939355023335300855761035471118589"
      val h2_mod_im = "-0.563244690541683044541704017745001782663464904049401943619370496860336233444427020179220986244723929040949"
      val h1_up_re = "0.0470022739824946034572262642205886111050635180925354071068491888897636907836284935211377300286226331514369"
      val h1_up_im = "-0.0292568733094638327974823650374622837755122455442927233431849187434117148463498028724961503243032028769363"
      val h2_dn_re = "0.0212125752334318427800727746903355644990910247050458640148694475257956498691965469156215004392555504206441"
      val h2_dn_im = "0.015264971041555723890290643655179510226784448475182086166919797237486960788604446922026087545035330776055"
      val h1_neg_re = "0.114508553705735274847554361286409514634659819610421813978290102760153830520055058538583364399985880567188"
      val h1_neg_im = "0.453812101714971840294969645137226019644149924533567799747488957440905710420055424747165529870140392512062"
      val h2_neg_re = "-0.42902328838088965725062282654836543215361210592923757113058453219679623416120806725060784548232187232593"
      val h2_neg_im = "0.184793172026289585992925227761203134035071514648747317400909709446740872064573342381329732858577056490766"

      (* H1 + H2 = 2*J, H1 - H2 = 2i*Y, Wronskian H1*H2' - H1'*H2 = -4i/(pi*z) *)
      val jv = SB.besselJComplex P (nu, zMod)
      val yv = SB.besselYComplex P (nu, zMod)
      val nuM1 = CB.sub P (nu, CB.one)
      val nuP1 = CB.add P (nu, CB.one)
      val h1Prime = CB.mul2Exp (CB.sub P (SB.besselH1 P (nuM1, zMod), SB.besselH1 P (nuP1, zMod)), z ~1)
      val h2Prime = CB.mul2Exp (CB.sub P (SB.besselH2 P (nuM1, zMod), SB.besselH2 P (nuP1, zMod)), z ~1)
      val wronskian = CB.sub P (CB.mul P (h1_mod, h2Prime), CB.mul P (h1Prime, h2_mod))
      val wronskRhs = CB.divide P (CB.rect (RB.zero, RB.fromInt ~4),
        CB.mul P (CB.fromRealBall (RC.pi P), zMod))

      (* besselJH *)
      val zJH = cbRat (P, 7, 5, 3, 10)
      val jh0 = SB.besselJH P (0, zJH)
      val jh1 = SB.besselJH P (1, zJH)
      val jh2 = SB.besselJH P (2, zJH)
      val jhm1 = SB.besselJH P (~1, zJH)
      val jhm2 = SB.besselJH P (~2, zJH)
      val jhPref = CB.sqrt P (CB.divide P (CB.fromInt 2, CB.mul P (CB.fromRealBall (RC.pi P), zJH)))
      val jh0Exact = CB.mul P (jhPref, CE.sin P zJH)
      val jhm1Exact = CB.mul P (jhPref, CE.cos P zJH)
      val jhRec = CB.sub P (CB.add P (jh2, jh0), CB.mul P (CB.divide P (CB.fromInt 3, zJH), jh1))

      val jh0_re = "0.68671268055479128331494139045921485026852834668634840757589005623109186197291353678693798192820927219389774430"
      val jh0_im = "-0.038044441400315055622332769672889211576006088249354698539311737587199027888872697586347016976786878072455509038"
      val jh2_re = "0.10183459766726848601956730109248717423533903091622565583406098322051887285486225139678403209939113365908246943"
      val jh2_im = "0.051200232512676391721982898623650706910735631936913202056228353594531173052332652383624876954550513573477023597"
      val jhm1_re = "0.096733883594574068873804753134054567481979328830358536717024700481381000895294762079751367877476784387680583086"
      val jhm1_im = "-0.21147020536254946038113229259063581960023631061363890321529771149235812218652027528001270760992668558802206277"
      val jhm2_re = "-0.72182798563949316541688625222042736177813818433435342242430238170729964958142894377603461741381390266528613332"
      val jhm2_im = "0.19661929632028650205927259190074604947109127532652641830346988696949935536678333856973394430222121716491163724"

      (* besselJZero & besselYZero *)
      val jz_0_1 = SB.besselJZero P (RB.zero, 1)
      val jz_0_3 = SB.besselJZero P (RB.zero, 3)
      val jz_25_1 = SB.besselJZero P (RB.fromRational P (q (5, 2)), 1)
      val yz_0_1 = SB.besselYZero P (RB.zero, 1)
      val yz_0_3 = SB.besselYZero P (RB.zero, 3)
      val yz_15_2 = SB.besselYZero P (RB.fromRational P (q (3, 2)), 2)

      val jz_0_1_ref = "2.4048255576957727686216318793264546431242449091459671357069990905967658386771940292044363437601452547868924504"
      val jz_0_3_ref = "8.6537279129110122169541987126609466855657952312753556188914765830225999566509987722673226402832293758198471931"
      val jz_25_1_ref = "5.7634591968945497914064666539527350764090876841673834290915711656353011009999110636308452105848392887142181631"
      val yz_0_1_ref = "0.89357696627916752158488710205833824122514686193001448706922894511012618862099584684769808552123415470839190078"
      val yz_0_3_ref = "7.0860510603017726976236245968203524689715103811777644698551676523535777615411253281230682090835624801352492944"
      val yz_15_2_ref = "6.1212504668980683012874826523037781136354656133535536250622482469040381084578877778684346566137498247345391176"

      fun checkBracket (label : string, f : RB.t -> RB.t, r : RB.t) : unit =
        let
          val eps = RB.fromBigFloat (BF.from2Exp (z ~100))
          val rMid = RB.fromBigFloat (RB.mid r)
          val lo = RB.sub P (rMid, eps)
          val hi = RB.add P (rMid, eps)
        in
          Expect.that (label ^ "-root-containsZero", RB.containsZero (f r));
          Expect.that (label ^ "-sign-change",
            RB.provablyLt (RB.mul P (f lo, f hi), RB.zero))
        end
    in
      expectCBMatch ("besselH1-mod-256", 200, h1_mod, h1_mod_re, h1_mod_im);
      expectCBMatch ("besselH2-mod-256", 200, h2_mod, h2_mod_re, h2_mod_im);
      expectCBMatch ("besselH1-upper-256", 200, h1_up, h1_up_re, h1_up_im);
      expectCBMatch ("besselH2-lower-256", 200, h2_dn, h2_dn_re, h2_dn_im);
      expectCBMatch ("besselH1-negx-256", 200, h1_neg, h1_neg_re, h1_neg_im);
      expectCBMatch ("besselH2-negx-256", 200, h2_neg, h2_neg_re, h2_neg_im);
      expectCBMatch ("besselH1-mod-128", 95,
        SB.besselH1 P128 (cbRat (P128, 1, 2, 1, 4), cbRat (P128, 23, 10, 7, 10)),
        h1_mod_re, h1_mod_im);
      expectCBMatch ("besselH2-mod-128", 95,
        SB.besselH2 P128 (cbRat (P128, 1, 2, 1, 4), cbRat (P128, 23, 10, 7, 10)),
        h2_mod_re, h2_mod_im);

      expectCBZero ("H1 + H2 = 2*J",
        CB.sub P (CB.add P (h1_mod, h2_mod), CB.mul2Exp (jv, z 1)), ~200);
      expectCBZero ("H1 - H2 = 2i*Y",
        CB.sub P (CB.sub P (h1_mod, h2_mod), CB.mul2Exp (CB.mulI yv, z 1)), ~200);
      expectCBZero ("Hankel Wronskian H1*H2'-H1'*H2 = -4i/(pi*z)",
        CB.sub P (wronskian, wronskRhs), ~190);

      expectCBMatch ("besselJH-0-256", 210, jh0, jh0_re, jh0_im);
      expectCBMatch ("besselJH-2-256", 200, jh2, jh2_re, jh2_im);
      expectCBMatch ("besselJH--1-256", 210, jhm1, jhm1_re, jhm1_im);
      expectCBMatch ("besselJH--2-256", 200, jhm2, jhm2_re, jhm2_im);
      expectCBMatch ("besselJH-2-128", 95,
        SB.besselJH P128 (2, cbRat (P128, 7, 5, 3, 10)), jh2_re, jh2_im);
      expectCBZero ("J_{1/2}(z) = sqrt(2/(pi*z))*sin(z)", CB.sub P (jh0, jh0Exact), ~210);
      expectCBZero ("J_{-1/2}(z) = sqrt(2/(pi*z))*cos(z)", CB.sub P (jhm1, jhm1Exact), ~210);
      expectCBZero ("besselJH recurrence", jhRec, ~200);

      expectRBMatch ("besselJZero(0,1)-256", 220, jz_0_1, jz_0_1_ref);
      expectRBMatch ("besselJZero(0,3)-256", 220, jz_0_3, jz_0_3_ref);
      expectRBMatch ("besselJZero(2.5,1)-256", 220, jz_25_1, jz_25_1_ref);
      expectRBMatch ("besselYZero(0,1)-256", 220, yz_0_1, yz_0_1_ref);
      expectRBMatch ("besselYZero(0,3)-256", 220, yz_0_3, yz_0_3_ref);
      expectRBMatch ("besselYZero(1.5,2)-256", 220, yz_15_2, yz_15_2_ref);
      expectRBMatch ("besselJZero(0,1)-128", 105, SB.besselJZero P128 (RB.zero, 1), jz_0_1_ref);
      expectRBMatch ("besselYZero(0,1)-128", 105, SB.besselYZero P128 (RB.zero, 1), yz_0_1_ref);

      checkBracket ("JZero(0,1)", fn x => SB.besselJReal P (RB.zero, x), jz_0_1);
      checkBracket ("JZero(2.5,1)", fn x => SB.besselJReal P (RB.fromRational P (q (5, 2)), x), jz_25_1);
      checkBracket ("YZero(0,1)", fn x => SB.besselYReal P (RB.zero, x), yz_0_1);
      checkBracket ("YZero(1.5,2)", fn x => SB.besselYReal P (RB.fromRational P (q (3, 2)), x), yz_15_2);
      expectRBZero ("J_{1/2} 2nd zero = 2*pi",
        RB.sub P (SB.besselJZero P (RB.fromRational P (q (1, 2)), 2), RC.tau P), ~220);
      expectRBZero ("Y_{-1/2} 2nd zero = 2*pi",
        RB.sub P (SB.besselYZero P (RB.fromRational P (q (~1, 2)), 2), RC.tau P), ~220);
      expectRBZero ("Y_{1/2} 2nd zero = 3*pi/2",
        RB.sub P (SB.besselYZero P (RB.fromRational P (q (1, 2)), 2),
          RB.mul P (RB.fromRational P (q (3, 2)), RC.pi P)), ~220);

      (* Regressions: Y_nu zeros for -1 < nu < -1/2 (k >= 2) and McMahon Pade pole near nu ~ 1.078 / 1.11325 *)
      expectRBMatch ("besselYZero(-0.9,2)-128", 105,
        SB.besselYZero P128 (RB.fromRational P128 (q (~9, 10)), 2),
        "5.6055896679628208550260787053594583256084342747534796253913805688332883148991962642292251913293990980233509517358576064712388986593724692743");
      expectRBMatch ("besselYZero(-0.6,2)-128", 105,
        SB.besselYZero P128 (RB.fromRational P128 (q (~3, 5)), 2),
        "6.11722482064816550139280859724540770580151621673445446385697722927846403435427558880438884072334826747062225816884380681278262530402867133");
      expectRBMatch ("besselYZero(-0.51,3)-128", 105,
        SB.besselYZero P128 (RB.fromRational P128 (q (~51, 100)), 3),
        "9.4085361828180674648929146468359882463065513294537305077781017937506911295821530397521392393972254904592336664520846437270734615671975607673");
      expectRBMatch ("besselJZero(1.078,1)-pade-pole-128", 105,
        SB.besselJZero P128 (RB.fromRational P128 (q (539, 500)), 1),
        "3.9365094944920114889756933233429806211545836036796675885906368350333677511973572290173533704644993516453072880776831037193273912361548538316");
      expectRBMatch ("besselYZero(1.11325,1)-pade-pole-128", 105,
        SB.besselYZero P128 (RB.fromRational P128 (q (4453, 4000)), 1),
        "2.3350501714850309283347433792150867172473949721498018811619169339858215399775363561693184851650090489052323415559857965606026130534305862784")
    end

  (* ---- 4. lerchPhi, lerchZeta, polylogMult, zetaMult, zetaMultAll, zetaMultConvert, zetaMultDual ---- *)
  fun testLerchPolylogMZV () =
    let
      val lpZ1 = cbRat (P, 7, 20, 1, 5)
      val lpS1 = cbRat (P, 9, 4, 1, 2)
      val lpA1 = cbRat (P, 7, 5, ~3, 10)
      val lp1 = SB.lerchPhi P (lpZ1, lpS1, lpA1)

      val lpZ2 = cbRat (P, ~1, 2, 1, 4)
      val lpS2 = cbRat (P, 3, 2, ~1, 4)
      val lpA2 = cbRat (P, 4, 5, 1, 10)
      val lp2 = SB.lerchPhi P (lpZ2, lpS2, lpA2)
      val lp3 = SB.lerchPhi P (cbRat (P, ~6, 5, 1, 2), lpS2, lpA2)
      val lp4 = SB.lerchPhi P (CB.fromInt ~200, lpS2, lpA2)

      val lp1_re = "0.44181860018897326965105083554325641932192683959220190201406493028859428984102593892693305357860868109512"
      val lp1_im = "0.143358562866562716119881808258778059524291534806772594792931809535172653240679612645398347887326083714769"
      val lp2_re = "1.13087297744789359975670011325312414024947260685788004471499335705776675568168608587756003206266985865534"
      val lp2_im = "-0.25958483354231700125613796421821327188062987164930348277915761489548033782748517637031690813239699302193"
      val lp3_re = "0.980848412664046125184490710420202499271886104440592691662960863414549656838323482480641451774580248536637"
      val lp3_im = "-0.237223397804183329213035493292932413072921415171255935590035472629754239312062285243214311566609191004262"
      val lp4_re = "0.0741326875568354234342274235113035634985408918040314818488410595058107248246341000512892066644239758039842"
      val lp4_im = "-0.0746310252818865166495651614231302491782416864459668180963929720790886454158969041038568397636969377099667"

      (* Phi(z, s, a) = z * Phi(z, s, a+1) + a^(-s) *)
      val lpShiftRhs = CB.add P (CB.mul P (lpZ2, SB.lerchPhi P (lpZ2, lpS2, CB.add P (lpA2, CB.one))),
        CE.pow P (lpA2, CB.neg lpS2))
      (* z * Phi(z, s, 1) = Li_s(z) *)
      val lpLiCheck = CB.sub P (CB.mul P (lpZ1, SB.lerchPhi P (lpZ1, lpS1, CB.one)),
        SB.polylogComplex P (lpS1, lpZ1))

      (* lerchZeta *)
      val lzLam0 = RB.zero
      val lzLamH = RB.fromRational P (q (1, 2))
      val lzLamQ = RB.fromRational P (q (1, 4))
      val lzS1 = cbRat (P, 5, 2, 3, 10)
      val lzA1 = RB.fromRational P (q (13, 10))
      val lz0 = SB.lerchZeta P (lzLam0, lzS1, lzA1)
      val lzh = SB.lerchZeta P (lzLamH, lzS1, lzA1)
      val lz1 = SB.lerchZeta P (lzLamQ, lzS1, lzA1)

      val lz0_re = "0.7575072207452631567974963215395907499263920690021650402485930525893551923800311240044934047776615501506993024845572"
      val lz0_im = "-0.1387576152486573206083216797511394790317988896526356653026500549592932161602372194311436269055776775521405286079170"
      val lzh_re = "0.4287185216980030997217405445418159467668366094864352033548442966775849400857532588402396488379753990966234653673701"
      val lzh_im = "-0.02102513979266800492361540400444341033792219837106882459399161213975716277991509338870559507558169092889400128712317"
      val lz1_re = "0.5029261018834397602543947946481342207371949529158027004547488135557264734026306899450010317663108805947595690742045"
      val lz1_im = "0.07501597136373468331499089478745994216304396653034367017433249413156297675358906167662637378552709512092709866664051"

      val lzPhiCheck = CB.sub P (lzh,
        SB.lerchPhi P (CE.expPiI P (CB.fromRealBall (RB.mul2Exp (lzLamH, z 1))), lzS1, CB.fromRealBall lzA1))
      val lzHurwitzCheck = CB.sub P (lz0, SB.hurwitzZetaComplex P (lzS1, CB.fromRealBall lzA1))

      (* polylogMult *)
      val pmX = cbRat (P, 3, 10, 1, 10)
      val pmY = cbRat (P, 2, 5, ~1, 5)
      val pm1 = SB.polylogMult P ([2, 1], [pmX, pmY])
      val pm2 = SB.polylogMult P ([2, 1, 1],
        [cbRat (P, 1, 4, ~1, 10), cbRat (P, 3, 10, 1, 5), cbRat (P, ~1, 5, 3, 20)])
      val pmZ085 = CB.mul P (CB.fromRational P (q (17, 20)), CE.expPiI P (CB.fromRational P (q (1, 6))))
      val pm085 = SB.polylogMult P ([1, 2], [pmZ085, CB.one])

      val pm1_re = "0.013037081844579739439222763489572190943861807500436249117051866844839000654517546815878175198599249809420828613"
      val pm1_im = "0.0030736716283996834146977551781105151447575918583132298722296233632714718016570875465707913777774404754211790121"
      val pm2_re = "-3.3307137108106343602383253666668943295592222125945481214787120604120153626150041576891177391152072444969694462e-5"
      val pm2_im = "2.6276292524645887434793257119409864099457543446929343494039835787121172917311434805912832320517303449115851283e-5"
      val pm085_re = "-0.1364142249536471695118302206585019752623381796869511442152434939624314371457433331454410877957957877382254554149759"
      val pm085_im = "0.6578742832511602086452264195824719011575871599799938896790360364157362881138280275836460611410018219471664553249202"

      (* Reviewer counterexamples: lerchPhi straddling s=2 near z=1, and negative integer a=-2005 *)
      val lpStrad = SB.lerchPhi P128 (CB.fromRational P128 (q (999, 1000)),
        CB.fromRealBall (RB.addError2Exp (RB.fromInt 2, z ~100)), CB.fromRational P128 (q (3, 2)))
      val lpStrad_re = "0.9288974993357097466634484112611998108482554368948036932228275575072504695121009519851564184470425629850904964732996"
      val lpNegA = SB.lerchPhi P128 (CB.fromRational P128 (q (1, 2)),
        CB.fromRational P128 (q (3, 2)), CB.fromInt ~2005)

      (* Stuffle identity: Li_2(x) * Li_1(y) = Li_{2,1}(x,y) + Li_{1,2}(y,x) + Li_3(x*y) *)
      val stuffleLhs = CB.mul P (SB.polylogComplex P (CB.fromInt 2, pmX), SB.polylogComplex P (CB.one, pmY))
      val stuffleRhs = CB.add P (CB.add P (pm1, SB.polylogMult P ([1, 2], [pmY, pmX])),
        SB.polylogComplex P (CB.fromInt 3, CB.mul P (pmX, pmY)))

      (* zetaMult *)
      val zm21 = SB.zetaMult P [2, 1]
      val zm22 = SB.zetaMult P [2, 2]
      val zm211 = SB.zetaMult P [2, 1, 1]
      val zm321 = SB.zetaMult P [3, 2, 1]
      val zm312 = SB.zetaMult P [3, 1, 2]

      val zm21_ref = "1.2020569031595942853997381615114499907649862923404988817922715553418382057863130901864558736093352581461991578"
      val zm22_ref = "0.81174242528335364363700277240587592708106321393904518076223216158309046214022663491768222695627493792474311043"
      val zm211_ref = "1.0823232337111381915160036965411679027747509519187269076829762154441206161869688465569096359416999172329908139"
      val zm321_ref = "0.032309028991669881698406491680195415633103082361056167102449177510763378204532029436014347190497449945490021189"
      val zm312_ref = "0.079221397565207165999032810077801091674243848510051937871501223495024453044792538208502886836488947264468663577"

      (* zetaMultAll weight 4 *)
      val zma4 = SB.zetaMultAll P 4
      val zma4_128 = SB.zetaMultAll P128 4
      val zma4Refs = [
        "1.6449340668482264364724151666460251892189499012067984377355582293700074704032008738336289006197587053040043190",
        zm21_ref,
        zm21_ref,
        zm211_ref,
        "0.27058080842778454787900092413529197569368773797968172692074405386103015404674221163922740898542497930824770348",
        zm22_ref,
        zm211_ref
      ]
    in
      expectCBMatch ("lerchPhi-1-256", 220, lp1, lp1_re, lp1_im);
      expectCBMatch ("lerchPhi-2-256", 210, lp2, lp2_re, lp2_im);
      expectCBMatch ("lerchPhi-3-contour-256", 200, lp3, lp3_re, lp3_im);
      expectCBMatch ("lerchPhi-4-neg200-256", 200, lp4, lp4_re, lp4_im);
      expectCBMatch ("lerchPhi-1-128", 105,
        SB.lerchPhi P128 (cbRat (P128, 7, 20, 1, 5), cbRat (P128, 9, 4, 1, 2), cbRat (P128, 7, 5, ~3, 10)),
        lp1_re, lp1_im);
      expectCBZero ("lerchPhi shift identity", CB.sub P (lp2, lpShiftRhs), ~210);
      expectCBZero ("z*Phi(z,s,1) = Li_s(z)", lpLiCheck, ~210);

      expectCBMatch ("lerchZeta-0-256", 220, lz0, lz0_re, lz0_im);
      expectCBMatch ("lerchZeta-half-256", 220, lzh, lzh_re, lzh_im);
      expectCBMatch ("lerchZeta-quarter-256", 210, lz1, lz1_re, lz1_im);
      expectCBMatch ("lerchZeta-half-128", 105,
        SB.lerchZeta P128 (RB.fromRational P128 (q (1, 2)), cbRat (P128, 5, 2, 3, 10), RB.fromRational P128 (q (13, 10))),
        lzh_re, lzh_im);
      expectCBZero ("lerchZeta = lerchPhi(e^(2pi*i*lam))", lzPhiCheck, ~210);
      expectCBZero ("lerchZeta(0,s,a) = hurwitzZeta", lzHurwitzCheck, ~210);

      expectCBMatch ("polylogMult-1-256", 210, pm1, pm1_re, pm1_im);
      expectCBMatch ("polylogMult-2-256", 200, pm2, pm2_re, pm2_im);
      expectCBMatch ("polylogMult-085-256", 200, pm085, pm085_re, pm085_im);
      expectCBMatch ("polylogMult-1-128", 100,
        SB.polylogMult P128 ([2, 1], [cbRat (P128, 3, 10, 1, 10), cbRat (P128, 2, 5, ~1, 5)]),
        pm1_re, pm1_im);
      expectCBMatch ("lerchPhi-strad-s2-128", 70, lpStrad, lpStrad_re, "0");
      Expect.that ("lerchPhi-negA-2005-indet", not (CB.isFinite lpNegA));
      (* Regressions: polylogMultDirect depth-3 binomial tail bound, lerchContour integer-s tail bound *)
      expectCBMatch ("polylogMult-211-depth3-128", 105,
        SB.polylogMult P128 ([2, 1, 1], [CB.fromRational P128 (q (1, 2)),
                                         CB.fromRational P128 (q (1, 2)),
                                         CB.fromRational P128 (q (1, 2))]),
        "0.0014099632973110944162499686501483912309359046433807832638389555194802334831986372683805858678662324163801989726844800794956284742889269835578",
        "0.0");
      expectCBMatch ("lerchPhi-m2-5-1.5-contour-128", 105,
        SB.lerchPhi P128 (CB.fromInt ~2, CB.fromInt 5, CB.fromRational P128 (q (3, 2))),
        "0.11623871823742953038742189986793092920244884252319634595832086286791141736166488240411246869022072564323626919533478919999631691704189289391",
        "0.0");
      expectCBZero ("polylogMult stuffle identity", CB.sub P (stuffleLhs, stuffleRhs), ~210);
      expectCBZero ("polylogMult([2,1],[1,1]) = zetaMult([2,1])",
        CB.sub P (SB.polylogMult P ([2, 1], [CB.one, CB.one]), CB.fromRealBall zm21), ~210);

      expectRBMatch ("zetaMult([2,1])-256", 220, zm21, zm21_ref);
      expectRBMatch ("zetaMult([2,2])-256", 220, zm22, zm22_ref);
      expectRBMatch ("zetaMult([2,1,1])-256", 220, zm211, zm211_ref);
      expectRBMatch ("zetaMult([3,2,1])-256", 210, zm321, zm321_ref);
      expectRBMatch ("zetaMult([3,1,2])-256", 210, zm312, zm312_ref);
      expectRBMatch ("zetaMult([2,1])-128", 105, SB.zetaMult P128 [2, 1], zm21_ref);

      (* MZV mathematical identities *)
      expectRBZero ("zeta([2,1]) = zeta(3)", RB.sub P (zm21, SB.zetaReal P (RB.fromInt 3)), ~220);
      expectRBZero ("zeta([2,2]) = 3/4*zeta(4)",
        RB.sub P (zm22, RB.mul P (RB.fromRational P (q (3, 4)), SB.zetaReal P (RB.fromInt 4))), ~220);
      expectRBZero ("zeta([2,1,1]) = zeta(4)", RB.sub P (zm211, SB.zetaReal P (RB.fromInt 4)), ~220);
      expectRBZero ("MZV duality zeta([3,1,2]) = zeta(dual([3,1,2]))",
        RB.sub P (zm312, SB.zetaMult P (SB.zetaMultDual [3, 1, 2])), ~210);

      (* zetaMultAll *)
      Expect.that ("zetaMultAll(4) length = 7", Vector.length zma4 = 7);
      Expect.that ("zetaMultAll-128(4) length = 7", Vector.length zma4_128 = 7);
      let
        fun checkZma (i, []) = ()
          | checkZma (i, refStr :: rest) =
              (expectRBMatch ("zetaMultAll(4)[" ^ Int.toString i ^ "]-256", 210, Vector.sub (zma4, i), refStr);
               expectRBMatch ("zetaMultAll(4)[" ^ Int.toString i ^ "]-128", 100, Vector.sub (zma4_128, i), refStr);
               checkZma (i + 1, rest))
      in
        checkZma (0, zma4Refs)
      end;

      (* zetaMultConvert (0=evec, 1=avec, 2=index) *)
      expectIntListEq ("zetaMultConvert([2,1],0)", SB.zetaMultConvert ([2, 1], 0), [0, 1, 1]);
      expectIntListEq ("zetaMultConvert([0,1,1],1)", SB.zetaMultConvert ([0, 1, 1], 1), [2, 1]);
      expectIntListEq ("zetaMultConvert([2,1],2)", SB.zetaMultConvert ([2, 1], 2), [3]);
      expectIntListEq ("zetaMultConvert([3,1,2],0)", SB.zetaMultConvert ([3, 1, 2], 0), [0, 0, 1, 1, 0, 1]);
      expectIntListEq ("zetaMultConvert([3,1,2],1)", SB.zetaMultConvert ([3, 1, 2], 1), [3, 1, 2]);
      expectIntListEq ("zetaMultConvert([3,1,2],2)", SB.zetaMultConvert ([3, 1, 2], 2), [22]);

      (* zetaMultDual *)
      expectIntListEq ("zetaMultDual([2,1])", SB.zetaMultDual [2, 1], [3]);
      expectIntListEq ("zetaMultDual([2,1,1])", SB.zetaMultDual [2, 1, 1], [4]);
      expectIntListEq ("zetaMultDual([2,2])", SB.zetaMultDual [2, 2], [2, 2]);
      expectIntListEq ("zetaMultDual([3,1])", SB.zetaMultDual [3, 1], [3, 1]);
      expectIntListEq ("zetaMultDual([3,1,2])", SB.zetaMultDual [3, 1, 2], [2, 3, 1]);
      expectIntListEq ("zetaMultDual involution", SB.zetaMultDual (SB.zetaMultDual [3, 1, 2]), [3, 1, 2])
    end

  (* ---- 5. gammaMellinInvInit, gammaMellinInv, gammaMellinInvAsymp ---- *)
  fun testGammaMellinInv () =
    let
      val sh1 = [cbRat (P, 1, 4, 1, 10)]
      val t1 = CB.fromRational P (q (6, 5))
      val d1_0 = SB.gammaMellinInvInit P {gammaShifts = sh1, derivOrder = 0}
      val d1_1 = SB.gammaMellinInvInit P {gammaShifts = sh1, derivOrder = 1}
      val d1_2 = SB.gammaMellinInvInit P {gammaShifts = sh1, derivOrder = 2}
      val v1_0 = SB.gammaMellinInv P (d1_0, t1)
      val v1_1 = SB.gammaMellinInv P (d1_1, t1)
      val v1_2 = SB.gammaMellinInv P (d1_2, t1)

      val sh2_00 = [CB.zero, CB.zero]
      val t2 = CB.fromRational P (q (3, 2))
      val d2_00 = SB.gammaMellinInvInit P {gammaShifts = sh2_00, derivOrder = 0}
      val v2_00 = SB.gammaMellinInv P (d2_00, t2)

      (* Check Bessel K0 identity: 4*K0(2*pi*t) and scaled u -> t = sqrt(u)/pi gives 2*(2*K0(2*sqrt(u))) *)
      val twoPiT = CB.mul P (CB.fromRealBall (RC.tau P), t2)
      val k0Identity = CB.sub P (v2_00, CB.mul2Exp (SB.besselKComplex P (CB.zero, twoPiT), z 2))
      val u = RB.fromRational P (q (9, 4))
      val tFromU = CB.fromRealBall (RB.divide P (RB.sqrt P u, RC.pi P))
      val k0SqrtU = CB.sub P (SB.gammaMellinInv P (d2_00, tFromU),
        CB.fromRealBall (RB.mul2Exp (SB.besselKReal P (RB.zero, RB.mul2Exp (RB.sqrt P u, z 1)), z 2)))

      val sh2 = [CB.fromRational P (q (1, 5)), CB.fromRational P (q (7, 10))]
      val d2_1 = SB.gammaMellinInvInit P {gammaShifts = sh2, derivOrder = 1}
      val d2_2 = SB.gammaMellinInvInit P {gammaShifts = sh2, derivOrder = 2}
      val v2_1 = SB.gammaMellinInv P (d2_1, t2)
      val v2_2 = SB.gammaMellinInv P (d2_2, t2)

      val sh3 = [CB.zero, CB.fromRational P (q (1, 2)), CB.one]
      val d3_0 = SB.gammaMellinInvInit P {gammaShifts = sh3, derivOrder = 0}
      val d3_1 = SB.gammaMellinInvInit P {gammaShifts = sh3, derivOrder = 1}
      val d3_2 = SB.gammaMellinInvInit P {gammaShifts = sh3, derivOrder = 2}
      val v3_0 = SB.gammaMellinInv P (d3_0, t1)
      val v3_1 = SB.gammaMellinInv P (d3_1, t1)
      val v3_2 = SB.gammaMellinInv P (d3_2, t1)

      val sh4 = [CB.zero, CB.fromRational P (q (1, 4)), CB.fromRational P (q (1, 2)), CB.fromRational P (q (3, 4))]
      val d4_0 = SB.gammaMellinInvInit P {gammaShifts = sh4, derivOrder = 0}
      val d4_1 = SB.gammaMellinInvInit P {gammaShifts = sh4, derivOrder = 1}
      val d4_2 = SB.gammaMellinInvInit P {gammaShifts = sh4, derivOrder = 2}
      val v4_0 = SB.gammaMellinInv P (d4_0, t2)
      val v4_1 = SB.gammaMellinInv P (d4_1, t2)
      val v4_2 = SB.gammaMellinInv P (d4_2, t2)

      (* Asymptotic regime comparisons *)
      val tBig1 = CB.fromInt 4
      val tBig2 = CB.fromInt 5
      val tBig3 = CB.fromInt 6
      val t100 = CB.fromInt 100
      val a1_big = SB.gammaMellinInvAsymp P (sh1, tBig1, 1)
      val i1_big = SB.gammaMellinInv P (d1_1, tBig1)
      val a2_big = SB.gammaMellinInvAsymp P (sh2_00, tBig2, 2)
      val i2_big = SB.gammaMellinInv P (SB.gammaMellinInvInit P {gammaShifts = sh2_00, derivOrder = 2}, tBig2)
      val a3_big = SB.gammaMellinInvAsymp P (sh3, tBig3, 1)
      val i3_big = SB.gammaMellinInv P (d3_1, tBig3)
      val a4_big = SB.gammaMellinInvAsymp P (sh4, tBig2, 2)
      val i4_big = SB.gammaMellinInv P (d4_2, tBig2)
      val a3_100 = SB.gammaMellinInvAsymp P (sh3, t100, 1)
      val i3_100 = SB.gammaMellinInv P (d3_1, t100)
      val a4_100 = SB.gammaMellinInvAsymp P (sh4, t100, 2)
      val i4_100 = SB.gammaMellinInv P (d4_2, t100)

      (* Exact d=1 formula: 2 * t^a * exp(-pi*t^2) *)
      val d1Exact = CB.mul2Exp (CB.mul P (CE.pow P (t1, List.hd sh1),
        CE.exp P (CB.mul P (CB.neg (CB.fromRealBall (RC.pi P)), CB.sqr P t1))), z 1)

      val gm1_0_re = "0.02270132317899129760047786786568277780048952488001675994822082267432568160667415924033178118004125056496383419126360"
      val gm1_0_im = "0.0004139399254747101869141390911491417110813234472913046615964633421505763428999778397474075703419542224113165308823464"
      val gm1_1_re = "-0.1664689969669612422273431083983574236874785632889873469986208450373056301286185865327917042380392501306143780708753"
      val gm1_1_im = "-0.001143019093300748382271965681283167483595673783440593908657441611583035538740385645200013721387127065462423084893717"
      val gm1_2_re = "1.074011801204392993200395107098589077703469115041982226641377720434239354026007622184639176775428094476507424437064"
      val gm1_2_im = "-0.009741591068772299064568995244131385008261215494527825147454942583062775279608928947670739081554530856880882341326213"
      val gm2_0_ref = "0.00013012828888459813528642549226015037285333112330754781734444546365680035035941927878312363286810201719674200069"
      val gm2_1_ref = "-0.00098866081982967852229699679575064392573167103341682167708076115805710803335840873841295348575110019754935299295"
      val gm2_2_ref = "0.0062412180362121332806642717706785882681193980783409360614765522576323555094081055049433590931590489766518277264"
      val gm3_0_ref = "5.2780761763468394065161947103260299463347900769928980263029666825305806953060523782912653133713387214864882976e-5"
      val gm3_1_ref = "-0.00031904018528821719198764309268788004682633006251253062872162976318136485999834893149872108058586697297725733356"
      val gm3_2_ref = "0.0020207837317056176960038412798247638733414888359254006088434267625600797987253488112337807313358704775646938880"
      val gm4_0_ref = "4.8826274543639724010220305850369722072072250645720043672650963689065561914945484811377796672454832518829860850e-7"
      val gm4_1_ref = "-2.6223061598671550786415150840662896282997641105606052059908849031418859654363503886502065794711369395543510526e-6"
      val gm4_2_ref = "1.4995378249241405709364053095366529075515542556940908549557229118411583749426689925940761140109050704756904240e-5"
      val gm1_big_re = "-1.038856754982089544841103295579392993540789340911162180776336861246057653505027970530468716813863611266488997877561e-20"
      val gm1_big_im = "-1.438898808767572149512920039229183157642560418925675243058585799835780874195743058791927314048881402647141344631397e-21"
      val gm2_big_ref = "8.2463150004905893877892241944388052433930372438262534881207874636986511037136116595546638878475275246960286857e-13"
      val gm3_big_ref = "-1.8146719272506447507071892326594901074431619161873165493158242108696401440133138295286126072769114764182221016e-13"
      val gm4_big_ref = "8.2019145680850591052724284982944498972616890386510205963079371910662198701471300116575889390525643856805532583e-12"
      val gm3_100_ref = "-9.50842378140940864569382737124876815902935459403417632812636495941746562923995286361725837973815935618979920239420409104e-89"
      val gm4_100_ref = "5.368120947431146459940705803460055292820179983868423797781312146676824141645610418376529918990519515018890414197933e-56"
    in
      expectCBMatch ("gm-d1-0-256", 200, v1_0, gm1_0_re, gm1_0_im);
      expectCBMatch ("gm-d1-1-256", 200, v1_1, gm1_1_re, gm1_1_im);
      expectCBMatch ("gm-d1-2-256", 190, v1_2, gm1_2_re, gm1_2_im);
      expectCBZero ("gm-d1-0 exact 2*t^a*exp(-pi*t^2)", CB.sub P (v1_0, d1Exact), ~210);

      expectCBMatch ("gm-d2-00-256", 200, v2_00, gm2_0_ref, "0");
      expectCBMatch ("gm-d2-1-256", 190, v2_1, gm2_1_ref, "0");
      expectCBMatch ("gm-d2-2-256", 190, v2_2, gm2_2_ref, "0");
      expectCBZero ("gm-d2-00 = 4*K_0(2*pi*t)", k0Identity, ~200);
      expectCBZero ("gm-d2-00 at sqrt(u)/pi = 4*K_0(2*sqrt(u))", k0SqrtU, ~200);

      expectCBMatch ("gm-d3-0-256", 190, v3_0, gm3_0_ref, "0");
      expectCBMatch ("gm-d3-1-256", 180, v3_1, gm3_1_ref, "0");
      expectCBMatch ("gm-d3-2-256", 180, v3_2, gm3_2_ref, "0");

      expectCBMatch ("gm-d4-0-256", 180, v4_0, gm4_0_ref, "0");
      expectCBMatch ("gm-d4-1-256", 170, v4_1, gm4_1_ref, "0");
      expectCBMatch ("gm-d4-2-256", 170, v4_2, gm4_2_ref, "0");

      (* 128-bit checks *)
      expectCBMatch ("gm-d1-0-128", 100,
        SB.gammaMellinInv P128 (SB.gammaMellinInvInit P128 {gammaShifts = [cbRat (P128, 1, 4, 1, 10)], derivOrder = 0},
          CB.fromRational P128 (q (6, 5))),
        gm1_0_re, gm1_0_im);
      expectCBMatch ("gm-d3-0-128", 95,
        SB.gammaMellinInv P128 (SB.gammaMellinInvInit P128 {gammaShifts = [CB.zero, CB.fromRational P128 (q (1, 2)), CB.one], derivOrder = 0},
          CB.fromRational P128 (q (6, 5))),
        gm3_0_ref, "0");

      (* Asymptotic expansion checks *)
      expectCBMatch ("gmAsymp-d1-1", 180, a1_big, gm1_big_re, gm1_big_im);
      expectCBMatch ("gmAsymp-d2-2", 180, a2_big, gm2_big_ref, "0");
      expectCBMatch ("gmAsymp-d3-1-t6", 30, a3_big, gm3_big_ref, "0");
      expectCBMatch ("gmAsymp-d4-2-t5", 30, a4_big, gm4_big_ref, "0");
      expectCBMatch ("gmAsymp-d3-1-t100", 200, a3_100, gm3_100_ref, "0");
      expectCBMatch ("gmAsymp-d4-2-t100", 200, a4_100, gm4_100_ref, "0");
      Expect.that ("gmAsymp-d1 overlaps gammaMellinInv", CB.overlaps (a1_big, i1_big));
      Expect.that ("gmAsymp-d2 overlaps gammaMellinInv", CB.overlaps (a2_big, i2_big));
      Expect.that ("gmAsymp-d3-t6 overlaps gammaMellinInv", CB.overlaps (a3_big, i3_big));
      Expect.that ("gmAsymp-d4-t5 overlaps gammaMellinInv", CB.overlaps (a4_big, i4_big));
      Expect.that ("gmAsymp-d3-t100 overlaps gammaMellinInv", CB.overlaps (a3_100, i3_100));
      Expect.that ("gmAsymp-d4-t100 overlaps gammaMellinInv", CB.overlaps (a4_100, i4_100));

      (* Reviewer counterexamples: complex t inside and outside Mellin sector for d=3 *)
      let
        val d3_128 = SB.gammaMellinInvInit P128 {gammaShifts = [CB.zero, CB.fromRational P128 (q (1, 2)), CB.one], derivOrder = 0}
        val tSecIn = CB.mul P128 (CB.fromRational P128 (q (3, 2)), CE.expPiI P128 (CB.fromRational P128 (q (1, 3))))
        val tSecOut = CB.mul P128 (CB.fromRational P128 (q (3, 2)), CE.expPiI P128 (CB.fromRational P128 (q (4, 5))))
        val gmSec = SB.gammaMellinInv P128 (d3_128, tSecIn)
        val gmOut = SB.gammaMellinInv P128 (d3_128, tSecOut)
        val gmSec_re = "-4.149909914547542440436546883675045654037335777968571667298930172974507384111583411556905739750830061652238225066976e-5"
        val gmSec_im = "-0.0001613077997842953215682118873764420497171774824771318176836678569510698958346318386200573866862993175152982115024813"
      in
        expectCBMatch ("gm-d3-complex-in-sector-128", 85, gmSec, gmSec_re, gmSec_im);
        Expect.that ("gm-d3-complex-out-sector-indet", not (CB.isFinite gmOut))
      end
    end

  (* ---- 6. dedekindEta, weber, thetaNull, ellJacobi, rootsOf1 ---- *)
  fun testModularThetaJacobiRoots () =
    let
      val tau1 = cbRat (P, 1, 4, 6, 5)
      val tau2 = cbRat (P, ~13, 10, 7, 20)
      val eta1 = SB.dedekindEta P tau1
      val eta2 = SB.dedekindEta P tau2

      val eta1_re = "0.72886443840983834522166568076905345923400226349039319129204319301921715518601992180627546232586367252947981256"
      val eta1_im = "0.047383263056056032596419148314791492421685971531013289136647215067867799569556990921077522233273426666162149512"
      val eta2_re = "0.92804976429012565707808840722475340992213924636133205140342408478329215808436421256717702024709606481052253617"
      val eta2_im = "-0.23354298212969911421377296475823854670456747132974156458407042569691048835389167296174000998008176496946631412"

      (* SL(2, Z) modular transformations on tau2 *)
      val etaShift = SB.dedekindEta P (CB.add P (tau2, CB.one))
      val expPi12 = CE.expPiI P (CB.fromRational P (q (1, 12)))
      val etaTCheck = CB.sub P (etaShift, CB.mul P (expPi12, eta2))

      val etaInv = SB.dedekindEta P (CB.neg (CB.inv P tau2))
      val sqrtMinITau = CB.sqrt P (CB.neg (CB.mulI tau2))
      val etaSCheck = CB.sub P (etaInv, CB.mul P (sqrtMinITau, eta2))

      (* Weber functions *)
      val w0 = SB.weber P (0, tau1)
      val w1 = SB.weber P (1, tau1)
      val w2 = SB.weber P (2, tau1)
      val w0_re = "1.1891405141613321486335971644774127071172256568021881719349762282294490035543152121717214432759735672108945949"
      val w0_im = "-0.019833616267989049215694209978810431267694413008388940430239262720706969845470607689449516863005516046247486275"
      val w1_re = "1.1497834397309654929259853672390068134567095706955857336236957139508275426951010730789861148766072035004884460"
      val w1_im = "-0.056734826347689852590743293540980403967977065267367331362511805680707402879980130909384832598259713757430150732"
      val w2_re = "1.0306975786915951364884310079116974654263500885034033005393650273758298614405552612434318216046306876800590346"
      val w2_im = "0.068105668325915553900475357494666229306058094878407456409122681839188064231489844289021630633167370838888814954"

      val weberProd = CB.sub P (CB.mul P (CB.mul P (w0, w1), w2), CB.fromRealBall (RC.sqrt2 P))
      val weber8 = CB.sub P (CB.powInt P (w0, z 8), CB.add P (CB.powInt P (w1, z 8), CB.powInt P (w2, z 8)))

      (* thetaNull *)
      val q1 = cbRat (P, 1, 5, 1, 10)
      val tn0 = SB.thetaNull P (q1, 0)
      val tn1 = SB.thetaNull P (q1, 1)
      val tn2 = SB.thetaNull P (q1, 2)
      val tn3 = SB.thetaNull P (q1, 3)
      val tn5 = SB.thetaNull P (q1, 5)
      val tn1_re = "1.2613885544760301589045729918546242806599628488495380595059007292775375414105030146620380978027887597759707656"
      val tn1_im = "-0.018979369730548573668339584196176406510478425757261890256858179975029489440721266002368296376127629968884989994"
      val tn3_re = "-0.41047894228518799030315166236748040734530667985555053090695974958397416041584306520734727229660091879966438016"
      val tn3_im = "1.4399575088833006107862356660800150629787118249828889803696400174933600937172852237111058811287571802005137533"
      val tn5_re = "-7.5682595770473536452943786786401819031064126260645600872201985081018993573297515639135157346361833161342802771"
      val tn5_im = "-14.148920986859826005965091973301670117522260352412821839845840955475788672652464647747829693134440622388473645"

      (* Jacobi derivative identity: theta_1'(0, q) = theta_2(0, tau) * theta_3(0, tau) * theta_4(0, tau) *)
      val qTau1 = CE.expPiI P tau1
      val th0 = SB.jacobiTheta P (CB.zero, tau1)
      val jacDerivCheck = CB.sub P (SB.thetaNull P (qTau1, 1),
        CB.mul P (CB.mul P (#t2 th0, #t3 th0), #t4 th0))

      (* ellJacobi *)
      val zJac = cbRat (P, 3, 10, 1, 5)
      val vJac = cbRat (P, 1, 5, ~3, 20)
      val ej1 = SB.ellJacobi P (zJac, tau1)
      val ej2 = SB.ellJacobi P (zJac, tau2)
      val ejV = SB.ellJacobi P (vJac, tau1)
      val ejSum = SB.ellJacobi P (CB.add P (zJac, vJac), tau1)
      val ej0 = SB.ellJacobi P (CB.zero, tau1)

      val m1 = CB.powInt P (CB.divide P (#t2 th0, #t3 th0), z 4)
      val halfPeriodK = CB.mul P (CB.fromRealBall (RC.halfPi P), CB.sqr P (#t3 th0))
      val ejK = SB.ellJacobi P (halfPeriodK, tau1)

      val sn1_re = "0.303147895415125147628997470501245338040712283385130961765631501146392360562878436852737294868154877244096"
      val sn1_im = "0.190584358037911386293517916659239358587161925702623760122120444647428907569501586031211920036304283492077"
      val cn1_re = "0.973624686565315990994086845272031317336066482020735080800991493029062675491699970904400981329091354128586"
      val cn1_im = "-0.0593403678393272249740744282321985876892178479058994624724270921488504795610437346724116659059211097168403"
      val dn1_re = "1.00458094227071582740763413381910105535107544236215816506831949996287222854860328727684272174523474282804"
      val dn1_im = "-0.020197171603143850147262090282078574943527696970038634456518166128764551260710712505417599527992293623574"
      val sn2_re = "0.230190185076850079702874347027290323045266494330511123999649745845513969467755196788926626818762854336934"
      val sn2_im = "0.157684336714033650443137659583485098337678849736315494267286686967790298340992257280959657743704533719882"
      val cn2_re = "0.986524489226757344246630675380357823476451542143805480040976771447765952569750135837501410921750295996009"
      val cn2_im = "-0.0367931937304200312045550477865885936500865234246490497812878352022139271887919018951087863744093916055685"
      val dn2_re = "0.365694321353634342060683197785916854847272975588691923154765633268770227614065063920944068698799882691184"
      val dn2_im = "0.0583734053253196624156253301918587993649296789164265644156168208204793854188411457587194980560846941291818"

      (* sn^2 + cn^2 = 1, dn^2 + m*sn^2 = 1, addition theorem *)
      val pyth1 = CB.sub P (CB.add P (CB.sqr P (#sn ej1), CB.sqr P (#cn ej1)), CB.one)
      val pyth2 = CB.sub P (CB.add P (CB.sqr P (#dn ej1), CB.mul P (m1, CB.sqr P (#sn ej1))), CB.one)
      val addNum = CB.add P (CB.mul P (#sn ej1, CB.mul P (#cn ejV, #dn ejV)),
        CB.mul P (#sn ejV, CB.mul P (#cn ej1, #dn ej1)))
      val addDen = CB.sub P (CB.one, CB.mul P (m1, CB.mul P (CB.sqr P (#sn ej1), CB.sqr P (#sn ejV))))
      val snAddCheck = CB.sub P (#sn ejSum, CB.divide P (addNum, addDen))

      (* rootsOf1 *)
      val r1 = SB.rootsOf1 P 1
      val r2 = SB.rootsOf1 P 2
      val r4 = SB.rootsOf1 P 4
      val r7 = SB.rootsOf1 P 7
      val r12 = SB.rootsOf1 P 12
      val r7_re = "0.62348980185873353052500488400423981063227473089640210536554943909685365245648728457594250732658537166705809221"
      val r7_im = "0.78183148246802980870844452667405775023233451870868752898063495804509173163393644170086800689099098223226157916"
      val r12_re = "0.86602540378443864676372317075293618347140262690519031402790348972596650845440001854057309337862428783781307071"
      val r12_im = "0.5"
      val sumR7 = List.foldl (fn (k, acc) => CB.add P (acc, CB.powInt P (r7, z k))) CB.zero [0, 1, 2, 3, 4, 5, 6]
    in
      expectCBMatch ("dedekindEta-fund-256", 220, eta1, eta1_re, eta1_im);
      expectCBMatch ("dedekindEta-nonfund-256", 210, eta2, eta2_re, eta2_im);
      expectCBMatch ("dedekindEta-fund-128", 105,
        SB.dedekindEta P128 (cbRat (P128, 1, 4, 6, 5)), eta1_re, eta1_im);
      expectCBZero ("eta(tau+1) = exp(pi*i/12)*eta(tau)", etaTCheck, ~210);
      expectCBZero ("eta(-1/tau) = sqrt(-i*tau)*eta(tau)", etaSCheck, ~210);

      expectCBMatch ("weber-0-256", 210, w0, w0_re, w0_im);
      expectCBMatch ("weber-1-256", 210, w1, w1_re, w1_im);
      expectCBMatch ("weber-2-256", 210, w2, w2_re, w2_im);
      expectCBMatch ("weber-0-128", 100,
        SB.weber P128 (0, cbRat (P128, 1, 4, 6, 5)), w0_re, w0_im);
      expectCBZero ("weber f*f1*f2 = sqrt(2)", weberProd, ~210);
      expectCBZero ("weber f^8 = f1^8 + f2^8", weber8, ~200);

      Expect.that ("thetaNull(q,0) = 0", CB.isZero tn0);
      Expect.that ("thetaNull(q,2) = 0", CB.isZero tn2);
      expectCBMatch ("thetaNull(q,1)-256", 220, tn1, tn1_re, tn1_im);
      expectCBMatch ("thetaNull(q,3)-256", 220, tn3, tn3_re, tn3_im);
      expectCBMatch ("thetaNull(q,5)-256", 220, tn5, tn5_re, tn5_im);
      expectCBMatch ("thetaNull(q,3)-128", 105,
        SB.thetaNull P128 (cbRat (P128, 1, 5, 1, 10), 3), tn3_re, tn3_im);
      expectCBZero ("thetaNull Jacobi derivative identity", jacDerivCheck, ~210);

      expectCBMatch ("ellJacobi-sn-256", 210, #sn ej1, sn1_re, sn1_im);
      expectCBMatch ("ellJacobi-cn-256", 210, #cn ej1, cn1_re, cn1_im);
      expectCBMatch ("ellJacobi-dn-256", 210, #dn ej1, dn1_re, dn1_im);
      expectCBMatch ("ellJacobi-nonfund-sn-256", 200, #sn ej2, sn2_re, sn2_im);
      expectCBMatch ("ellJacobi-nonfund-cn-256", 200, #cn ej2, cn2_re, cn2_im);
      expectCBMatch ("ellJacobi-nonfund-dn-256", 200, #dn ej2, dn2_re, dn2_im);
      expectCBMatch ("ellJacobi-sn-128", 100,
        #sn (SB.ellJacobi P128 (cbRat (P128, 3, 10, 1, 5), cbRat (P128, 1, 4, 6, 5))),
        sn1_re, sn1_im);
      expectCBZero ("ellJacobi sn^2+cn^2=1", pyth1, ~200);
      expectCBZero ("ellJacobi dn^2+m*sn^2=1", pyth2, ~200);
      expectCBZero ("ellJacobi addition theorem sn(u+v)", snAddCheck, ~190);
      Expect.that ("ellJacobi(0) sn=0", CB.isZero (#sn ej0));
      Expect.that ("ellJacobi(0) cn=1", CB.contains (#cn ej0, CB.one));
      Expect.that ("ellJacobi(0) dn=1", CB.contains (#dn ej0, CB.one));
      expectCBZero ("ellJacobi(K) sn=1", CB.sub P (#sn ejK, CB.one), ~190);
      expectCBZero ("ellJacobi(K) cn=0", #cn ejK, ~190);
      expectCBZero ("ellJacobi(K) dn=sqrt(1-m)", CB.sub P (#dn ejK, CB.sqrt P (CB.sub P (CB.one, m1))), ~190);

      Expect.that ("rootsOf1(1) = 1", CB.contains (r1, CB.one));
      Expect.that ("rootsOf1(2) = -1", CB.contains (r2, CB.neg CB.one));
      Expect.that ("rootsOf1(4) = i", CB.contains (r4, CB.i));
      expectCBMatch ("rootsOf1(7)-256", 230, r7, r7_re, r7_im);
      expectCBMatch ("rootsOf1(12)-256", 230, r12, r12_re, r12_im);
      expectCBMatch ("rootsOf1(7)-128", 110, SB.rootsOf1 P128 7, r7_re, r7_im);
      expectCBZero ("rootsOf1(7)^7 = 1", CB.sub P (CB.powInt P (r7, z 7), CB.one), ~230);
      expectCBZero ("sum_{k=0}^6 rootsOf1(7)^k = 0", sumR7, ~230);
      Expect.that ("rootsOf1(12)^6 <> 1",
        CB.ne (CB.powInt P (r12, z 6), CB.one) = RB.SurelyTrue);
      Expect.that ("rootsOf1(12)^4 <> 1",
        CB.ne (CB.powInt P (r12, z 4), CB.one) = RB.SurelyTrue)
    end

  val tests =
    Test.describe "realinf/special_ext"
      [Test.it "gamma-half" testGammaHalf,
       Test.it "hyper-u" testHyperU,
       Test.it "hankel-and-bessel-ext" testHankelAndBesselExt,
       Test.it "lerch-polylog-mzv" testLerchPolylogMZV,
       Test.it "gamma-mellin-inv" testGammaMellinInv,
       Test.it "modular-theta-jacobi-roots" testModularThetaJacobiRoots]
end

structure SpecialExtTestMain = Main (struct
  val name = "realinf/special_ext"
  val tests = SpecialExtTest.tests
end)
val () = SpecialExtTestMain.main ()
