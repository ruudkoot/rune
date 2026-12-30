(* libraries: test/unit math/algebra math/float rational math/realinf *)
(* Comprehensive unit, Wronskian/recurrence, 50-digit mpmath/SciPy golden, and
   certified SpecialBall Mathieu tests for Pillar 1 Track A (NAG S01-S22 parity). *)
structure SpecialNagTests =
struct
  val check = Expect.that
  val nan = 0.0 / 0.0
  structure RB = RealBall
  structure SB = SpecialBall

  fun relErr (a : real, b : real) : real =
    let val scale = Real.max (Real.abs a, Real.abs b)
    in if Real.== (scale, 0.0) then 0.0 else Real.abs (a - b) / scale end

  fun approxRel (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (1.0e~15, tol * Real.max (Real.abs a, Real.abs b))

  fun approxAbs (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun approxCRel (tol : real, z : Complex.t, w : Complex.t) : bool =
    Complex.isFinite z andalso Complex.isFinite w
    andalso Complex.abs (Complex.sub (z, w))
            <= Real.max (1.0e~15, tol * Real.max (Complex.abs z, Complex.abs w))

  fun checkRel (label : string, tol : real, got : real, refVal : real) : unit =
    check (label ^ " (got=" ^ Real.toString got ^ ", ref=" ^ Real.toString refVal ^ ")",
           approxRel (tol, got, refVal))

  fun checkCRel (label : string, tol : real, got : Complex.t, reRef : real, imRef : real) : unit =
    let val w = Complex.rect (reRef, imRef)
    in
      check (label ^ " (got=(" ^ Real.toString (#re got) ^ "," ^ Real.toString (#im got)
             ^ "), ref=(" ^ Real.toString reRef ^ "," ^ Real.toString imRef ^ "))",
             approxCRel (tol, got, w))
    end

  fun isDomainError (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomainError _ = false

  (* ---- 1. S13 & S20: Exponential, Logarithmic, Trig, Hyperbolic, Fresnel Integrals ---- *)

  fun testS13S20 () =
    let
      val e1Refs = [
        (0.01, 4.03792957653811381),
        (0.5, 0.559773594776160812),
        (1.0, 0.219383934395520274),
        (2.5, 0.0249149178702697355),
        (10.0, 4.15696892968532428e~6),
        (50.0, 3.78326402955045902e~24)
      ]
      val eiRefs = [
        (~5.0, ~0.0011482955912753258),
        (~0.5, ~0.559773594776160812),
        (0.1, ~1.62281281396927661),
        (0.3725, ~0.0000288741831887459646),
        (1.0, 1.89511781635593676),
        (5.0, 40.1852753558031775),
        (25.0, 3005950906.52554869),
        (50.0, 1.0585636897131691e20)
      ]
      val enRefs = [
        (0, 1.5, 0.148753440098953219),
        (1, 1.5, 0.100019582406632652),
        (2, 0.3, 0.469115225178963862),
        (2, 1.0, 0.148495506775922048),
        (2, 3.5, 0.00580189392089912552),
        (5, 0.4, 0.148666495618654441),
        (5, 4.0, 0.00215551135352546016),
        (25, 0.5, 0.0247349132796090215),
        (25, 5.0, 0.000230939152717438189)
      ]
      val liRefs = [
        (0.5, ~0.378671043061087977),
        (1.5, 0.125064986315296356),
        (2.0, 1.04516378011749278),
        (10.0, 6.16559950478729794),
        (100.0, 30.1261415840796299)
      ]
      val siciRefs = [
        (0.1, 0.0999444611082769557, ~1.72786838665729658),
        (1.0, 0.946083070367183015, 0.337403922900968135),
        (2.5, 1.77852017344382664, 0.285871196365383495),
        (10.0, 1.65834759421887405, ~0.0454564330044553726),
        (50.0, 1.55161707248593589, ~0.00562838632411630544)
      ]
      val shichiRefs = [
        (0.1, 0.100055572225057001, ~1.72286838619433361),
        (1.0, 1.05725087537572851, 0.837866940980208241),
        (3.0, 4.9734404758598068, 4.96039209476560976),
        (10.0, 1246.11449019942334, 1246.11448604245441),
        (25.0, 1502975453.26277434, 1502975453.26277434)
      ]
      val fresnelRefs = [
        (0.2, 0.00418760916165676233, 0.199921057594453096),
        (1.0, 0.438259147390354766, 0.779893400376822829),
        (1.6, 0.638887683509380835, 0.365461683440487653),
        (5.0, 0.499191381917116887, 0.563631188704012231),
        (15.0, 0.499969979809702743, 0.521220531674373458),
        (50.0, 0.493633802585938741, 0.499999189430727968)
      ]
    in
      List.app (fn (x, r) => checkRel ("expIntE1 " ^ Real.toString x, 1.0e~13, Special.expIntE1 x, r)) e1Refs;
      List.app (fn (x, r) =>
        let val tol = if Real.abs (x - 0.3725) < 0.01 then 1.0e~10 else 1.0e~13
        in checkRel ("expIntEi " ^ Real.toString x, tol, Special.expIntEi x, r) end) eiRefs;
      List.app (fn (n, x, r) =>
        checkRel ("expIntEn(" ^ Int.toString n ^ "," ^ Real.toString x ^ ")", 1.0e~13,
          Special.expIntEn (n, x), r)) enRefs;
      (* Recurrence identity: n * E_{n+1}(x) + x * E_n(x) = exp(-x) *)
      List.app (fn (n, x) =>
        checkRel ("En recurrence n=" ^ Int.toString n ^ " x=" ^ Real.toString x, 1.0e~13,
          Real.fromInt n * Special.expIntEn (n + 1, x) + x * Special.expIntEn (n, x),
          Math.exp (~x))) [(1, 0.5), (3, 1.0), (4, 2.5), (10, 0.7)];
      List.app (fn (x, r) => checkRel ("logIntLi " ^ Real.toString x, 1.0e~13, Special.logIntLi x, r)) liRefs;
      List.app (fn (x, siR, ciR) =>
        (checkRel ("sinIntSi " ^ Real.toString x, 1.0e~13, Special.sinIntSi x, siR);
         checkRel ("cosIntCi " ^ Real.toString x, 1.0e~13, Special.cosIntCi x, ciR))) siciRefs;
      checkRel ("sinIntSi odd", 1.0e~15, Special.sinIntSi ~2.5, ~(Special.sinIntSi 2.5));
      List.app (fn (x, shiR, chiR) =>
        (checkRel ("sinhIntShi " ^ Real.toString x, 1.0e~13, Special.sinhIntShi x, shiR);
         checkRel ("coshIntChi " ^ Real.toString x, 1.0e~13, Special.coshIntChi x, chiR))) shichiRefs;
      checkRel ("Shi + Chi = Ei", 1.0e~13, Special.sinhIntShi 2.5 + Special.coshIntChi 2.5, Special.expIntEi 2.5);
      checkRel ("Shi - Chi = E1", 1.0e~12, Special.sinhIntShi 2.5 - Special.coshIntChi 2.5, Special.expIntE1 2.5);
      List.app (fn (x, sR, cR) =>
        (checkRel ("fresnelS " ^ Real.toString x, 1.0e~13, Special.fresnelS x, sR);
         checkRel ("fresnelC " ^ Real.toString x, 1.0e~13, Special.fresnelC x, cR))) fresnelRefs;
      checkRel ("fresnelS odd", 1.0e~15, Special.fresnelS ~1.6, ~(Special.fresnelS 1.6));
      checkRel ("fresnelC odd", 1.0e~15, Special.fresnelC ~1.6, ~(Special.fresnelC 1.6));
      (* Edge cases *)
      check ("S13/S20 edges",
        Real.isNan (Special.expIntE1 ~1.0)
        andalso not (Real.isFinite (Special.expIntE1 0.0)) andalso Special.expIntE1 0.0 > 0.0
        andalso Real.== (Special.expIntEn (3, 0.0), 0.5)
        andalso Real.== (Special.logIntLi 0.0, 0.0)
        andalso Real.== (Special.sinIntSi Real.posInf, 0.5 * Math.pi)
        andalso Real.== (Special.fresnelS Real.posInf, 0.5)
        andalso Real.== (Special.fresnelC Real.negInf, ~0.5))
    end

  (* ---- 2. S14, S15, Lambert W, and elementary helpers ---- *)

  fun testS14S15Lambert () =
    let
      val erfcinvRefs = [
        (1.0e~300, 26.2094699605161239),
        (1.0e~100, 15.0655747025926457),
        (1.0e~15, 5.67584634746764698),
        (0.01, 1.82138636771844967),
        (0.25, 0.813419847597618542),
        (0.5, 0.476936276204469873),
        (1.0, 0.0),
        (1.75, ~0.813419847597618542),
        (1.999, ~2.32675376551354658)
      ]
      val erfiDawsonRefs = [
        (0.1, 0.113215174169599799, 0.0993359923978528666),
        (1.0, 1.65042575879754288, 0.538079506912768419),
        (3.0, 1629.99462260156565, 0.178271030610558287),
        (10.0, 1.5243074227086697e42, 0.050253847187598528),
        (25.0, 6.13598624982195125e269, 0.0200160385544664082)
      ]
      val wofzRefs = [
        (0.5, 0.5, 0.533156707912174914, 0.230488231384458409),
        (2.0, 0.1, 0.0402013981614512885, 0.331582687334563081),
        (1.0, 2.0, 0.218492615274890697, 0.092997809392601866),
        (~1.5, 0.8, 0.210663590247664177, ~0.27001624496296615),
        (1.5, ~0.8, ~0.505455331114754967, 0.540049692074922348),
        (~1.5, ~0.8, ~0.505455331114754967, ~0.540049692074922348),
        (10.0, 0.0, 3.72007597602083596e~44, 0.0567053942328875941),
        (0.0, 5.0, 0.110704637733068626, 0.0),
        (15.0, 12.0, 0.0183833664170495743, 0.0229169452802062563)
      ]
      val w0Refs = [
        (~0.367, ~0.932399184747928217),
        (~0.2, ~0.259171101819073764),
        (0.0, 0.0),
        (0.5, 0.351733711249195826),
        (1.0, 0.567143290409783873),
        (10.0, 1.74552800274069938),
        (1.0e6, 11.3833580861400526),
        (1.0e100, 224.843106445118502)
      ]
      val wm1Refs = [
        (~0.367, ~1.07079188676805217),
        (~0.2, ~2.54264135777352633),
        (~0.01, ~6.47277512439400467),
        (~1.0e~20, ~49.9629842766744725),
        (~1.0e~100, ~235.721158875685314)
      ]
      val wkRefs = [
        (0, 1.0, 2.0, 0.823771216709230499, 0.532928986795441605),
        (1, 1.0, 2.0, ~0.941414382865558156, 5.65456330283260994),
        (~1, 1.0, 2.0, ~0.449636536471719671, ~3.47662279074025756),
        (2, ~2.0, ~3.0, ~0.890054252309666137, 8.73523335360938961),
        (~1, ~0.35, 0.01, ~1.36000370786940075, ~0.107290369330888444),
        (1, ~0.35, ~0.01, ~1.36000370786940075, 0.107290369330888444)
      ]
    in
      (* Incomplete gamma & beta inverses roundtrip + extreme tails *)
      List.app (fn (a, p) =>
        let
          val x = Special.regGammaPInv (a, p)
          val xq = Special.regGammaQInv (a, p)
        in
          checkRel ("regGammaP(regGammaPInv(" ^ Real.toString a ^ "," ^ Real.toString p ^ "))",
            1.0e~12, Special.regGammaP (a, x), p);
          checkRel ("regGammaQ(regGammaQInv(" ^ Real.toString a ^ "," ^ Real.toString p ^ "))",
            1.0e~12, Special.regGammaQ (a, xq), p)
        end) [(0.3, 0.2), (1.0, 0.7), (2.5, 0.01), (2.5, 0.99), (50.0, 0.4), (50.0, 1.0e~10)];
      (* Deep upper tail regGammaQInv(a, 1e-80) *)
      checkRel ("regGammaQInv(1, 1e-80) = 80*ln10", 1.0e~13,
        Special.regGammaQInv (1.0, 1.0e~80), 80.0 * FloatConst.ln10);
      List.app (fn (a, b, p) =>
        let val x = Special.regBetaIInv (a, b, p)
        in
          checkRel ("regBetaI(regBetaIInv(" ^ Real.toString a ^ "," ^ Real.toString b ^ "," ^ Real.toString p ^ "))",
            1.0e~12, Special.regBetaI (a, b, x), p)
        end) [(0.5, 0.5, 0.3), (2.0, 3.0, 0.6875), (0.3, 4.0, 1.0e~8), (15.0, 25.0, 0.95), (2.0, 5.0, 1.0e~30)];

      (* erfcinv, erfi, dawson, faddeeva *)
      List.app (fn (y, r) => checkRel ("erfcinv " ^ Real.toString y, 1.0e~13, Special.erfcinv y, r)) erfcinvRefs;
      List.app (fn (x, eiR, dR) =>
        (checkRel ("erfi " ^ Real.toString x, 1.0e~13, Special.erfi x, eiR);
         checkRel ("dawson " ^ Real.toString x, 1.0e~13, Special.dawson x, dR))) erfiDawsonRefs;
      List.app (fn (x, y, rRe, rIm) =>
        checkCRel ("faddeeva(" ^ Real.toString x ^ "," ^ Real.toString y ^ ")", 1.0e~13,
          Special.faddeeva (Complex.rect (x, y)), rRe, rIm)) wofzRefs;
      (* Real part of faddeeva(10 + 0i) = exp(-100) preserved to full precision! *)
      checkRel ("faddeeva(10+0i).re = exp(-100)", 1.0e~14,
        #re (Special.faddeeva (Complex.rect (10.0, 0.0))), Math.exp ~100.0);

      (* Lambert W *)
      List.app (fn (x, r) => checkRel ("lambertW0 " ^ Real.toString x, 1.0e~13, Special.lambertW0 x, r)) w0Refs;
      List.app (fn (x, r) => checkRel ("lambertWm1 " ^ Real.toString x, 1.0e~13, Special.lambertWm1 x, r)) wm1Refs;
      List.app (fn (k, x, y, rRe, rIm) =>
        let
          val z = Complex.rect (x, y)
          val w = Special.lambertWComplex (k, z)
          val residual = Complex.sub (Complex.mul (w, Complex.exp w), z)
        in
          checkCRel ("lambertWComplex(" ^ Int.toString k ^ ")", 1.0e~13, w, rRe, rIm);
          check ("lambertWComplex residual w*exp(w)=z", Complex.abs residual < 1.0e~13 * Real.max (1.0, Complex.abs z))
        end) wkRefs;

      (* cbrt, sinPi, cosPi *)
      checkRel ("cbrt 27", 1.0e~15, Special.cbrt 27.0, 3.0);
      checkRel ("cbrt ~27", 1.0e~15, Special.cbrt ~27.0, ~3.0);
      checkRel ("cbrt 1e300", 1.0e~14, Special.cbrt 1.0e300, 1.0e100);
      checkRel ("cbrt 1e-300", 1.0e~14, Special.cbrt 1.0e~300, 1.0e~100);
      check ("sinPi/cosPi exact special points",
        Real.== (Special.sinPi 0.0, 0.0)
        andalso Real.== (Special.sinPi 1.0, 0.0)
        andalso Real.== (Special.sinPi ~5.0, 0.0)
        andalso Real.== (Special.sinPi 0.5, 1.0)
        andalso Real.== (Special.sinPi 1.5, ~1.0)
        andalso Real.== (Special.cosPi 0.0, 1.0)
        andalso Real.== (Special.cosPi 1.0, ~1.0)
        andalso Real.== (Special.cosPi 0.5, 0.0)
        andalso Real.== (Special.cosPi ~2.5, 0.0)
        andalso approxAbs (1.0e~15, Special.sinPi 0.25, Math.sqrt 0.5)
        andalso approxAbs (1.0e~15, Special.cosPi (1.0 / 3.0), 0.5))
    end

  (* ---- 3. S17, S18, S19: Airy, Real/Complex Bessel & Hankel, Spherical, Zeros, Kelvin, Struve ---- *)

  fun testS17S18S19 () =
    let
      val airyRefs = [
        (~10.0, 0.0402412384864431907, 0.996265044132790056, ~0.314679829643838633, 0.119414113399909238, 0.0402412384864431907, ~0.314679829643838633),
        (~2.0, 0.227407428201685576, 0.618259020741691041, ~0.412302587956398488, 0.278795166921169523, 0.227407428201685576, ~0.412302587956398488),
        (~0.5, 0.475728091610539589, ~0.204081670339547386, 0.38035265975105385, 0.505933713623847167, 0.475728091610539589, 0.38035265975105385),
        (0.0, 0.355028053887817239, ~0.258819403792806798, 0.614926627446000735, 0.448288357353826358, 0.355028053887817239, 0.614926627446000735),
        (0.5, 0.23169360648083349, ~0.224910532664683893, 0.854277043103155493, 0.544572564140592302, 0.293277159129947362, 0.674892411115630213),
        (2.0, 0.0349241304232743791, ~0.0530903844336536317, 3.29809499997821471, 4.10068204993288989, 0.230164918652511606, 0.500437254304094965),
        (10.0, 1.10475325528986859e~10, ~3.52063367673892364e~10, 455641153.548225141, 1429236134.48286578, 0.15812366685434615, 0.318340105336734445),
        (50.0, 4.58494172407482848e~104, ~3.2443318198287993e~103, 4.90909969944421933e101, 3.46879877954597672e102, 0.106053469759168041, 0.212231962714065278)
      ]
      val cAiryRefs = [
        (1.0, 2.0, ~0.219386254981427557, ~0.175385911408109418, 0.0488220324530611998, 0.133274057991748442,
                   0.170444978178914823, 0.38762243941329509, ~0.857239258605361776, 0.495506336309567384,
                   0.222935600346308435, ~0.0562287759206167514, 0.0399645558815177037, 0.109094977626927946),
        (~1.5, 0.8, 0.716348477128174927, 0.241113055115777617, ~0.270197936699540155, 0.540668396278756538,
                    0.269055774950692854, ~0.705413277944497988, 0.928049692666004041, 0.156776029350221215,
                    0.201146630702569272, ~0.195663463776018882, ~0.100314253055442423, 0.200729683527149275),
        (~1.5, ~0.8, 0.716348477128174927, ~0.241113055115777617, ~0.270197936699540155, ~0.540668396278756538,
                     0.269055774950692854, 0.705413277944497988, 0.928049692666004041, ~0.156776029350221215,
                     0.201146630702569272, 0.195663463776018882, ~0.100314253055442423, ~0.200729683527149275),
        (5.0, ~3.0, 0.000223262806099438772, 0.000169633646096079685, 218.38966593103717, ~86.910096584647255,
                    ~0.000633542743093198409, ~0.000261545562202391779, 442.018143519372593, ~345.058532740525613,
                    0.179086505926842928, 0.0234331562777528916, 0.339042776036061035, ~0.134925067475151534)
      ]
      val jyRefs = [
        (0.0, 1.5, 0.511827671735918129, 0.382448923797758844),
        (0.5, 3.0, 0.0650081828773757781, 0.456048820794633179),
        (1.3, 0.5, 0.137564982715090513, ~1.97697658065185677),
        (2.7, 5.5, 0.159671569402356377, 0.324729234875964447),
        (~0.7, 2.0, ~0.409031201395528812, 0.398488237826231306),
        (~2.3, 4.0, 0.169694481385489465, 0.398572570979559038),
        (5.0, 75.0, ~0.078523977013751367, ~0.0483836712969700994)
      ]
      val sphRefs = [
        (0, 1.5, 0.664996657736036287, ~0.0471581344451352734, 1.41951963672987833, 0.2336613573055404),
        (1, 0.05, 0.0166625003720065876, ~400.499687543400021, 0.0166708337053743676, 627.558828096876832),
        (3, 2.5, 0.10392046970240394, ~0.796603123253249456, 0.208438869825138959, 0.34865055393043134),
        (5, 10.0, ~0.0555345116214521809, 0.0938335416786918081, 236.839582706511412, 0.0000290529845103651305)
      ]
      val zeroRefs = [
        (0.0, 1, 2.40482555769577277, 0.893576966279167522),
        (0.0, 5, 14.9309177084877859, 13.3610974738727635),
        (1.0, 3, 10.1734681350627221, 8.59600586833116893),
        (2.5, 2, 9.09501133047635516, 7.4516100642145034),
        (10.0, 1, 14.4755006865545412, 12.1289277044154394),
        (10.0, 5, 28.887375063530457, 27.2065688815747738)
      ]
      val kelvinRefs = [
        (0.5, 0.999023463990838256, 0.0624932183821994587, 0.855905872118634214, ~0.671581695094367603),
        (2.0, 0.751734182713808229, 0.972291627306661206, ~0.0416645139915095323, ~0.202400067764704288),
        (8.0, 20.9739556107302561, ~35.0167251648815124, 0.00148583406851896254, 0.000369583956125959593),
        (15.0, ~2967.25453463512921, ~2952.70788734411728, ~1.51434720734720696e~8, 7.96289439837762662e~6)
      ]
      val struveRefs = [
        (0.0, 1.5, 0.736723465604399872, 1.21616251071718186),
        (0.5, 2.0, 0.798975293954004756, 1.55840203662988091),
        (1.0, 12.0, 0.583857324642443846, 18140.7166884860825),
        (2.5, 18.0, 7.8589025874473427, 5202253.32225058944),
        (0.0, 40.0, 0.141842019287664552, 14894774793419899.9),
        (~0.5, 3.0, 0.0650081828773757781, 4.61482290340760095),
        (~1.5, 12.0, 0.204663448496529688, 17181.6419610617591)
      ]
    in
      (* Real Airy + Wronskian Ai*Bi' - Ai'*Bi = 1/pi *)
      List.app (fn (x, aiR, aipR, biR, bipR, aieR, bieR) =>
        let
          val ai = Special.airyAi x
          val aip = Special.airyAiPrime x
          val bi = Special.airyBi x
          val bip = Special.airyBiPrime x
          val aie = Special.airyAie x
          val bie = Special.airyBie x
          val aipe = Special.airyAiPrimeE x
          val bipe = Special.airyBiPrimeE x
        in
          checkRel ("airyAi " ^ Real.toString x, 1.0e~12, ai, aiR);
          checkRel ("airyAiPrime " ^ Real.toString x, 1.0e~12, aip, aipR);
          checkRel ("airyBi " ^ Real.toString x, 1.0e~12, bi, biR);
          checkRel ("airyBiPrime " ^ Real.toString x, 1.0e~12, bip, bipR);
          checkRel ("airyAie " ^ Real.toString x, 1.0e~12, aie, aieR);
          checkRel ("airyBie " ^ Real.toString x, 1.0e~12, bie, bieR);
          checkRel ("Airy scaled Wronskian " ^ Real.toString x, 1.0e~12,
            aie * bipe - aipe * bie, FloatConst.invPi)
        end) airyRefs;

      (* Complex Airy + complex Wronskian *)
      List.app (fn (x, y, aiRe, aiIm, biRe, biIm, aipRe, aipIm, bipRe, bipIm, aieRe, aieIm, bieRe, bieIm) =>
        let
          val z = Complex.rect (x, y)
          val ai = Special.cAiryAi z
          val bi = Special.cAiryBi z
          val aip = Special.cAiryAiPrime z
          val bip = Special.cAiryBiPrime z
          val wr = Complex.sub (Complex.mul (ai, bip), Complex.mul (aip, bi))
        in
          checkCRel ("cAiryAi", 1.0e~12, ai, aiRe, aiIm);
          checkCRel ("cAiryBi", 1.0e~12, bi, biRe, biIm);
          checkCRel ("cAiryAiPrime", 1.0e~12, aip, aipRe, aipIm);
          checkCRel ("cAiryBiPrime", 1.0e~12, bip, bipRe, bipIm);
          checkCRel ("cAiryAie", 1.0e~12, Special.cAiryAie z, aieRe, aieIm);
          checkCRel ("cAiryBie", 1.0e~12, Special.cAiryBie z, bieRe, bieIm);
          checkCRel ("cAiry Wronskian", 1.0e~11, wr, FloatConst.invPi, 0.0)
        end) cAiryRefs;

      (* Real Bessel J, Y, Y0, Y1, Yn + Wronskian J_nu*Y_{nu+1} - J_{nu+1}*Y_nu = -2/(pi*x) *)
      List.app (fn (nu, x, jR, yR) =>
        let
          val jv = Special.besselJ (nu, x)
          val yv = Special.besselY (nu, x)
          val jv1 = Special.besselJ (nu + 1.0, x)
          val yv1 = Special.besselY (nu + 1.0, x)
        in
          checkRel ("besselJ(" ^ Real.toString nu ^ "," ^ Real.toString x ^ ")", 1.0e~12, jv, jR);
          checkRel ("besselY(" ^ Real.toString nu ^ "," ^ Real.toString x ^ ")", 1.0e~12, yv, yR);
          checkRel ("besselJe=besselJ", 1.0e~15, Special.besselJe (nu, x), jv);
          checkRel ("besselYe=besselY", 1.0e~15, Special.besselYe (nu, x), yv);
          checkRel ("JY Wronskian(" ^ Real.toString nu ^ "," ^ Real.toString x ^ ")", 1.0e~11,
            jv * yv1 - jv1 * yv, ~2.0 / (FloatConst.pi * x))
        end) jyRefs;
      checkRel ("besselY0=besselY(0)", 1.0e~14, Special.besselY0 1.5, 0.382448923797758844);
      checkRel ("besselY1=besselY(1)", 1.0e~14, Special.besselY1 2.0, Special.besselY (1.0, 2.0));
      checkRel ("besselYn(-2) = besselYn(2)", 1.0e~14, Special.besselYn (~2, 3.0), Special.besselYn (2, 3.0));

      (* Complex Bessel & Hankel across all 4 quadrants *)
      let
        fun checkAllC (nu, z, jRe, jIm, yRe, yIm, iRe, iIm, kRe, kIm, h1Re, h1Im, h2Re, h2Im, h1eRe, h1eIm, h2eRe, h2eIm) =
          let
            val jv = Special.cBesselJ (nu, z)
            val yv = Special.cBesselY (nu, z)
            val iv = Special.cBesselI (nu, z)
            val kv = Special.cBesselK (nu, z)
            val h1 = Special.hankelH1 (nu, z)
            val h2 = Special.hankelH2 (nu, z)
            val h1e = Special.hankelH1e (nu, z)
            val h2e = Special.hankelH2e (nu, z)
            val jv1 = Special.cBesselJ (nu + 1.0, z)
            val yv1 = Special.cBesselY (nu + 1.0, z)
            val wrJY = Complex.sub (Complex.mul (jv, yv1), Complex.mul (jv1, yv))
            val wrRef = Complex.divide ({re = ~2.0 / FloatConst.pi, im = 0.0}, z)
          in
            checkCRel ("cBesselJ", 1.0e~12, jv, jRe, jIm);
            checkCRel ("cBesselY", 1.0e~12, yv, yRe, yIm);
            checkCRel ("cBesselI", 1.0e~12, iv, iRe, iIm);
            checkCRel ("cBesselK", 1.0e~12, kv, kRe, kIm);
            checkCRel ("hankelH1", 1.0e~12, h1, h1Re, h1Im);
            checkCRel ("hankelH2", 1.0e~12, h2, h2Re, h2Im);
            checkCRel ("hankelH1e", 1.0e~12, h1e, h1eRe, h1eIm);
            checkCRel ("hankelH2e", 1.0e~12, h2e, h2eRe, h2eIm);
            check ("cBessel JY Wronskian",
              Complex.abs (Complex.sub (wrJY, wrRef)) <= 1.0e~10 * Complex.abs wrRef
              orelse Complex.abs z > 20.0)
          end
      in
        checkAllC (0.0, Complex.rect (1.5, 2.0),
          0.848155186378067973, ~1.74904515709278012, 1.76391109134439174, 0.784028863694033975,
          0.131288464514319358, 1.11150276132800655, ~0.130084897223283205, ~0.111842031976356454,
          0.0641263226840339982, 0.0148659342516116187, 1.63218405007210195, ~3.51295624843717186,
          0.143087678571008193, ~0.464875894097381574, 0.489861266421844797, 0.186708382518054225);
        checkAllC (0.5, Complex.rect (~1.5, 2.0),
          ~0.731113744178613541, 1.75171762764566363, ~1.69294728646646416, ~0.696327451738550302,
          1.1654290297455357, 0.0827901253549014894, ~3.55037303064411995, ~0.122337204208164437,
          ~0.0347862924400632391, 0.0587703411791994695, ~1.42744119591716384, 3.4446649141121278,
          ~0.45135166683820503, ~0.225675833419102515, 0.45135166683820503, 0.225675833419102515);
        checkAllC (2.3, Complex.rect (~1.5, ~2.0),
          0.529682266255672575, 0.494838282735929183, 0.363962689132774759, ~0.472435384265180433,
          ~0.0477697496058221025, 0.556513341960895614, ~1.08574747670334453, ~1.78298079910240193,
          1.00211765052085301, 0.858800971868703942, 0.0572468819904921422, 0.130875593603154424,
          ~0.106341412904387033, 0.143503648602009684, 0.994546503359825985, ~0.353534594836532086);
        checkAllC (~0.7, Complex.rect (1.5, ~2.0),
          ~1.21457049008927495, 1.28251005036874244, 1.3518733473583102, 1.22850117836295386,
          ~0.071529771049810405, ~1.10484859112776137, ~0.14531020733064077, 0.109818290931108215,
          ~2.44307166845222881, 2.63438339772705263, 0.0139306882736789136, ~0.0693632969895677633,
          0.332243813804718288, 0.35502513660035872, 0.518526708105506192, 0.0664218965702721977);
        checkAllC (1.0, Complex.rect (10.0, 25.0),
          ~2078901034.95397001, ~5052768317.75105181, 5052768317.75105181, ~2078901034.95397001,
          1272.59999389219252, ~1104.45859727372472, 9.80314607785551445e~6, ~5.04338525929715707e~6,
          1.55202671107235773e~12, 1.50638684863424777e~12, ~4157802069.90794003, ~10105536635.5021036,
          ~0.152777667672090492, ~0.030215489424267261, ~0.0278999338193800014, 0.149173185111882073)
      end;

      (* Spherical Bessel *)
      List.app (fn (n, x, jR, yR, iR, kR) =>
        (checkRel ("sphBesselJ(" ^ Int.toString n ^ "," ^ Real.toString x ^ ")", 1.0e~12, Special.sphBesselJ (n, x), jR);
         checkRel ("sphBesselY(" ^ Int.toString n ^ "," ^ Real.toString x ^ ")", 1.0e~12, Special.sphBesselY (n, x), yR);
         checkRel ("sphBesselI(" ^ Int.toString n ^ "," ^ Real.toString x ^ ")", 1.0e~12, Special.sphBesselI (n, x), iR);
         checkRel ("sphBesselK(" ^ Int.toString n ^ "," ^ Real.toString x ^ ")", 1.0e~12, Special.sphBesselK (n, x), kR)))
        sphRefs;

      (* Bessel zeros *)
      List.app (fn (nu, k, jzR, yzR) =>
        let
          val jz = Special.besselJZero (nu, k)
          val yz = Special.besselYZero (nu, k)
        in
          checkRel ("besselJZero(" ^ Real.toString nu ^ "," ^ Int.toString k ^ ")", 1.0e~13, jz, jzR);
          checkRel ("besselYZero(" ^ Real.toString nu ^ "," ^ Int.toString k ^ ")", 1.0e~13, yz, yzR);
          check ("J_nu(j_{nu,k}) ~ 0", Real.abs (Special.besselJ (nu, jz)) < 1.0e~13);
          check ("Y_nu(y_{nu,k}) ~ 0", Real.abs (Special.besselY (nu, yz)) < 1.0e~13)
        end) zeroRefs;

      (* Kelvin & Struve *)
      List.app (fn (x, berR, beiR, kerR, keiR) =>
        (checkRel ("kelvinBer " ^ Real.toString x, 1.0e~12, Special.kelvinBer x, berR);
         checkRel ("kelvinBei " ^ Real.toString x, 1.0e~12, Special.kelvinBei x, beiR);
         checkRel ("kelvinKer " ^ Real.toString x, 1.0e~12, Special.kelvinKer x, kerR);
         checkRel ("kelvinKei " ^ Real.toString x, 1.0e~12, Special.kelvinKei x, keiR))) kelvinRefs;
      List.app (fn (nu, x, hR, lR) =>
        (checkRel ("struveH(" ^ Real.toString nu ^ "," ^ Real.toString x ^ ")", 1.0e~12, Special.struveH (nu, x), hR);
         checkRel ("struveL(" ^ Real.toString nu ^ "," ^ Real.toString x ^ ")", 1.0e~12, Special.struveL (nu, x), lR)))
        struveRefs
    end

  (* ---- 4. S21: Carlson & Legendre Elliptic Integrals and Jacobian Elliptic Functions ---- *)

  fun testS21 () =
    let
      val keRefs = [
        (~1.0, 1.31102877714605991, 1.91009889451385601),
        (0.0, 1.57079632679489662, 1.57079632679489662),
        (0.5, 1.85407467730137192, 1.3506438810476755),
        (0.99, 3.69563736298987424, 1.01599354502522395)
      ]
      val feRefs = [
        (0.7, 0.3, 0.716517715985393128, 0.684140607806700292),
        (2.5, 0.8, 3.83517567689154411, 1.74941615393770326),
        (~1.2, 0.5, ~1.340733523660133, ~1.0827171193001841),
        (5.0, 0.4, 5.70058456116659006, 4.42295698718571054)
      ]
      val piRefs = [
        (0.5, 0.7, 0.3, 0.77872203404749353),
        (~0.4, 1.2, 0.6, 1.20573632030518721),
        (0.8, 2.5, 0.5, 8.11734601987891535)
      ]
      val jacRefs = [
        (0.5, 0.3, 0.474215622711820626, 0.88040873642646243, 0.9656789647459512),
        (2.0, 0.9, 0.981615869518493796, 0.190867191286117485, 0.364399857626901667),
        (~1.3, 0.7, ~0.898731076260418891, 0.438500230973472947, 0.659240257261836538),
        (1.0, ~0.5, 0.876509785669388373, 0.481384041723240818, 1.17649254234232126),
        (0.8, 2.0, 0.609253444206872866, 0.792975561238846031, 0.507563278265996804)
      ]
    in
      checkRel ("carlsonRc(0,1)", 1.0e~14, Special.carlsonRc (0.0, 1.0), 1.57079632679489662);
      checkRel ("carlsonRc(2,1)", 1.0e~14, Special.carlsonRc (2.0, 1.0), 0.881373587019543025);
      checkRel ("carlsonRc(1,-2) PV", 1.0e~14, Special.carlsonRc (1.0, ~2.0), 0.380172998150473174);
      checkRel ("carlsonRf(1,2,3)", 1.0e~14, Special.carlsonRf (1.0, 2.0, 3.0), 0.726945935468908199);
      checkRel ("carlsonRf(0,0.5,1)", 1.0e~14, Special.carlsonRf (0.0, 0.5, 1.0), 1.85407467730137192);
      checkRel ("carlsonRd(0,2,1)", 1.0e~14, Special.carlsonRd (0.0, 2.0, 1.0), 1.79721035210338831);
      checkRel ("carlsonRd(2,3,4)", 1.0e~14, Special.carlsonRd (2.0, 3.0, 4.0), 0.165105272942610533);
      checkRel ("carlsonRj(1,2,3,4)", 1.0e~14, Special.carlsonRj (1.0, 2.0, 3.0, 4.0), 0.239848099749567762);
      checkRel ("carlsonRj(0,1,2,3)", 1.0e~14, Special.carlsonRj (0.0, 1.0, 2.0, 3.0), 0.77688623778582332);
      checkRel ("carlsonRj(1,2,3,-1) PV", 1.0e~13, Special.carlsonRj (1.0, 2.0, 3.0, ~1.0), ~0.093240452438676412);
      checkRel ("carlsonRj(0.5,2,5,-3) PV", 1.0e~13, Special.carlsonRj (0.5, 2.0, 5.0, ~3.0), ~0.239438188694663617);
      (* Homogeneity at huge scale 1e150 *)
      checkRel ("carlsonRf scale 1e150", 1.0e~14,
        Special.carlsonRf (1.0e150, 2.0e150, 3.0e150), 0.726945935468908199e~75);

      List.app (fn (m, kR, eR) =>
        (checkRel ("ellipK " ^ Real.toString m, 1.0e~14, Special.ellipK m, kR);
         checkRel ("ellipE " ^ Real.toString m, 1.0e~14, Special.ellipE m, eR))) keRefs;
      (* Legendre relation: E(m)*K(1-m) + E(1-m)*K(m) - K(m)*K(1-m) = pi/2 *)
      List.app (fn m =>
        let
          val km = Special.ellipK m
          val em = Special.ellipE m
          val kp = Special.ellipK (1.0 - m)
          val ep = Special.ellipE (1.0 - m)
        in
          checkRel ("Legendre relation m=" ^ Real.toString m, 1.0e~14,
            em * kp + ep * km - km * kp, FloatConst.halfPi)
        end) [0.1, 0.35, 0.7, 0.95];

      List.app (fn (phi, m, fR, eR) =>
        (checkRel ("ellipF", 1.0e~14, Special.ellipF (phi, m), fR);
         checkRel ("ellipEInc", 1.0e~14, Special.ellipEInc (phi, m), eR))) feRefs;
      List.app (fn (n, phi, m, piR) =>
        checkRel ("ellipPi", 1.0e~13, Special.ellipPi (n, phi, m), piR)) piRefs;

      List.app (fn (u, m, snR, cnR, dnR) =>
        let val r = Special.jacobiEllip (u, m)
        in
          checkRel ("jacobi sn", 1.0e~13, #sn r, snR);
          checkRel ("jacobi cn", 1.0e~13, #cn r, cnR);
          checkRel ("jacobi dn", 1.0e~13, #dn r, dnR);
          checkRel ("sn^2 + cn^2 = 1", 1.0e~14, #sn r * #sn r + #cn r * #cn r, 1.0);
          checkRel ("dn^2 + m*sn^2 = 1", 1.0e~14, #dn r * #dn r + m * #sn r * #sn r, 1.0);
          if m >= 0.0 andalso m <= 1.0 then
            checkRel ("F(am(u,m), m) = u", 1.0e~13, Special.ellipF (#ph r, m), u)
          else ()
        end) jacRefs
    end

  (* ---- 5. S22: Hypergeometric, Mathieu, Orthogonal Polynomials, Zeta, Dilog ---- *)

  fun testS22 () =
    let
      val hyp1f1Refs = [
        (0.5, 1.5, 2.0, 2.36445389280520928),
        (2.0, 3.0, ~5.0, 0.0767657854404389758),
        (~2.0, 1.5, 3.0, ~0.6),
        (1.5, 2.5, 50.0, 1.53969708328956918e20),
        (~1.5, 2.5, 4.0, ~0.572695292102679305),
        (1.5, 2.5, ~45.0, 0.00440369699734001224)
      ]
      val hypURefs = [
        (0.5, 1.0, 1.5, 0.72927314700103089),
        (1.0, 1.0, 2.0, 0.361328616888222585),
        (2.5, 1.0, 0.2, 0.475673242025408377),
        (3.0, 5.0, 10.0, 0.0013),
        (~2.0, 1.5, 3.0, ~2.25),
        (~0.5, 2.0, 1.5, 0.567084402030245868),
        (1.5, 2.5, 50.0, 0.0028284271247461901)
      ]
      val hyp2f1Refs = [
        (0.5, 0.5, 1.0, 0.5, 1.18034059901609623),
        (1.0, 2.0, 3.0, 0.8, 2.52949347635656394),
        (0.5, 1.5, 2.0, 0.9, 2.08431772331299579),
        (0.5, 0.5, 1.5, ~3.0, 0.760345996300946348),
        (0.5, 2.5, 4.5, ~3.0, 0.62740570257206228),
        (~3.0, 2.0, 1.5, 2.5, ~7.57142857142857143)
      ]
      val cHyp2f1Refs = [
        (Complex.rect (0.5, 0.2), Complex.rect (1.0, ~0.3), Complex.rect (2.0, 0.1), Complex.rect (0.3, 0.2),
         1.08767489001008264, 0.0815611327115676122),
        (Complex.fromReal 0.5, Complex.fromReal 0.5, Complex.fromReal 1.0, Complex.rect (0.5, 0.8660254037844386),
         0.982741433491641252, 0.263324773472689151),
        (Complex.rect (0.3, 0.4), Complex.rect (0.7, ~0.2), Complex.rect (1.5, 0.1), Complex.rect (0.5, ~0.8660254037844386),
         1.1632613387973329, ~0.224289190544395744),
        (Complex.fromReal 0.5, Complex.fromReal 1.5, Complex.fromReal 2.5, Complex.rect (~2.5, 1.5),
         0.626868294786118626, 0.0983552286076110529),
        (Complex.fromReal 0.5, Complex.fromReal 0.5, Complex.fromReal 2.0, Complex.rect (0.85, 0.1),
         1.16976578407358832, 0.0389182925459313),
        (Complex.rect (0.4, 0.1), Complex.rect (1.2, ~0.3), Complex.rect (2.3, 0.2), Complex.rect (2.0, 1.5),
         0.842204366180551171, 0.6134376562831484)
      ]
      val mathieuEvenRefs = [
        (0, 1.0, 0.5, ~0.45513860410741355, 0.50023520246109751, 0.46510640673379872, 0.35460961980662825),
        (1, 2.0, 0.7, 2.37919988048868603, 0.85500548252639147, 0.33613490167629678, 0.36651741613546607),
        (2, 1.5, 0.4, 4.74677946811538739, 0.91709764067940111, 0.43261617273671948, ~0.67689236640406691),
        (3, 3.0, 1.1, 9.91550629045213369, ~0.78777439378148828, 0.31103708610585945, 0.22703126750089231)
      ]
      val mathieuOddRefs = [
        (1, 1.0, 0.5, ~0.11024881699209517, 0.36986839755591103, 0.40462549819476684, ~0.43963249127120702),
        (2, 2.0, 0.7, 3.67223270649719090, 0.90973081269408189, 0.4501237443771845, ~0.25781770176340363),
        (3, 1.5, 0.4, 9.09260841986484301, 0.89330461924601272, 0.094498182692285618, ~1.3113519452950593),
        (4, 3.0, 1.1, 16.2727011962172241, ~0.76454348854174174, 0.40071479828343726, ~0.12412299579069284)
      ]
      val zetaRefs = [
        (~3.5, 0.00444101133547943196),
        (~1.0, ~0.0833333333333333333),
        (0.5, ~1.46035450880958681),
        (1.5, 2.61237534868548834),
        (2.0, 1.64493406684822644),
        (3.0, 1.20205690315959429),
        (10.0, 1.00099457512781809)
      ]
      val hurwitzRefs = [
        (2.0, 0.5, 4.93480220054467931),
        (3.5, 2.5, 0.0651712515896597072),
        (0.5, 1.5, ~2.01911220579472542),
        (0.5, 1.0e~6, 998.539644185003242),
        (0.01, 0.5, ~0.00354239705492617124),
        (0.0, 0.3, 0.2),
        (~1.5, 0.7, 0.0234782743331614838),
        (~1.5, 1.0e~6, ~0.0254855127197181351),
        (~2.0, 1.2, ~0.056),
        (~10.5, 0.7, 0.00714839298164219369),
        (~15.0, 0.7, ~0.136978182513007379)
      ]
      val dilogRefs = [
        (~5.0, ~2.74927912606080829),
        (~1.0, ~0.822467033424113218),
        (~0.7, ~0.60515840233770525),
        (~0.2, ~0.190800137777535629),
        (0.3, 0.326129510075476056),
        (0.5, 0.582240526465012506),
        (0.85, 1.18058112383025494),
        (1.0, 1.64493406684822644)
      ]
    in
      List.app (fn (a, b, x, r) => checkRel ("hyp1f1", 1.0e~12, Special.hyp1f1 (a, b, x), r)) hyp1f1Refs;
      List.app (fn (a, b, x, r) => checkRel ("hypU", 1.0e~12, Special.hypU (a, b, x), r)) hypURefs;
      List.app (fn (a, b, c, x, r) => checkRel ("hyp2f1", 1.0e~12, Special.hyp2f1 (a, b, c, x), r)) hyp2f1Refs;
      List.app (fn (a, b, c, z, rRe, rIm) =>
        checkCRel ("cHyp2f1", 1.0e~12, Special.cHyp2f1 (a, b, c, z), rRe, rIm)) cHyp2f1Refs;

      (* Mathieu A, B, Ce, Se, Mc, Ms *)
      List.app (fn (r, q, x, aR, ceR, mc1R, mc2R) =>
        (checkRel ("mathieuA(" ^ Int.toString r ^ ")", 1.0e~13, Special.mathieuA (r, q), aR);
         checkRel ("mathieuCe(" ^ Int.toString r ^ ")", 1.0e~13, Special.mathieuCe (r, q, x), ceR);
         checkRel ("mathieuMc1(" ^ Int.toString r ^ ")", 1.0e~12, Special.mathieuMc (1, r, q, x), mc1R);
         checkRel ("mathieuMc2(" ^ Int.toString r ^ ")", 1.0e~12, Special.mathieuMc (2, r, q, x), mc2R)))
        mathieuEvenRefs;
      List.app (fn (r, q, x, bR, seR, ms1R, ms2R) =>
        (checkRel ("mathieuB(" ^ Int.toString r ^ ")", 1.0e~13, Special.mathieuB (r, q), bR);
         checkRel ("mathieuSe(" ^ Int.toString r ^ ")", 1.0e~13, Special.mathieuSe (r, q, x), seR);
         checkRel ("mathieuMs1(" ^ Int.toString r ^ ")", 1.0e~12, Special.mathieuMs (1, r, q, x), ms1R);
         checkRel ("mathieuMs2(" ^ Int.toString r ^ ")", 1.0e~12, Special.mathieuMs (2, r, q, x), ms2R)))
        mathieuOddRefs;
      (* Mathieu negative q *)
      checkRel ("mathieuA(0, -1.5)", 1.0e~13, Special.mathieuA (0, ~1.5), ~0.93681849412362694);
      checkRel ("mathieuA(1, -1.5)", 1.0e~13, Special.mathieuA (1, ~1.5), ~0.73326515324347041);
      checkRel ("mathieuB(1, -1.5)", 1.0e~13, Special.mathieuB (1, ~1.5), 2.1659399101853514);
      checkRel ("mathieuCe(0, -1.5, 0.6)", 1.0e~13, Special.mathieuCe (0, ~1.5, 0.6), 0.76494657573325353);
      checkRel ("mathieuCe(1, -1.5, 0.6)", 1.0e~13, Special.mathieuCe (1, ~1.5, 0.6), 0.77157706373938961);
      checkRel ("mathieuCe(2, -1.5, 0.6)", 1.0e~12, Special.mathieuCe (2, ~1.5, 0.6), ~0.052862579861252264);
      checkRel ("mathieuSe(1, -1.5, 0.6)", 1.0e~13, Special.mathieuSe (1, ~1.5, 0.6), 0.76437083035084319);
      checkRel ("mathieuSe(2, -1.5, 0.6)", 1.0e~13, Special.mathieuSe (2, ~1.5, 0.6), 1.0052734304893223);

      (* Orthogonal polynomials & spherical harmonics *)
      checkRel ("chebyshevT(5, 0.4)", 1.0e~14, Special.chebyshevT (5, 0.4), 0.88384);
      checkRel ("chebyshevU(5, 0.4)", 1.0e~14, Special.chebyshevU (5, 0.4), 0.67968);
      checkRel ("legendreP(6, 0.3)", 1.0e~14, Special.legendreP (6, 0.3), 0.1291811875);
      checkRel ("assocLegendreP(4, 2, 0.3)", 1.0e~14, Special.assocLegendreP (4, 2, 0.3), ~2.52525);
      checkRel ("assocLegendreP(4, -2, 0.3)", 1.0e~14, Special.assocLegendreP (4, ~2, 0.3), ~0.00701458333333333);
      checkCRel ("sphericalHarmonic(3, 2, 0.7, 0.5)", 1.0e~14,
        Special.sphericalHarmonic (3, 2, 0.7, 0.5), 0.175274472426822938, 0.272973817292346711);
      checkCRel ("sphericalHarmonic(3, -2, 0.7, 0.5)", 1.0e~14,
        Special.sphericalHarmonic (3, ~2, 0.7, 0.5), 0.175274472426822938, ~0.272973817292346711);
      (* High-degree overflow-safe spherical harmonic l=80, m=40 (where (l+m)! overflows f64!) *)
      checkCRel ("sphericalHarmonic(80, 40, 1.1, 0.3)", 1.0e~12,
        Special.sphericalHarmonic (80, 40, 1.1, 0.3), 0.160125432242975601, ~0.101817345922923355);
      checkRel ("hermiteH(6, 1.5)", 1.0e~14, Special.hermiteH (6, 1.5), ~201.0);
      checkRel ("laguerreL(4, 1.5, 2.0)", 1.0e~14, Special.laguerreL (4, 1.5, 2.0), ~1.76822916666666667);
      checkRel ("jacobiP(4, 1.5, 0.5, 0.3)", 1.0e~14, Special.jacobiP (4, 1.5, 0.5, 0.3), ~0.559125);

      (* Zeta, Hurwitz zeta, dilog *)
      List.app (fn (x, r) => checkRel ("riemannZeta " ^ Real.toString x, 1.0e~13, Special.riemannZeta x, r)) zetaRefs;
      List.app (fn (s, a, r) => checkRel ("hurwitzZeta(" ^ Real.toString s ^ "," ^ Real.toString a ^ ")",
        1.0e~13, Special.hurwitzZeta (s, a), r)) hurwitzRefs;
      List.app (fn (x, r) => checkRel ("dilog " ^ Real.toString x, 1.0e~14, Special.dilog x, r)) dilogRefs
    end

  (* ---- 6. Certified Arbitrary-Precision SpecialBall Mathieu (128-bit & 256-bit) ---- *)

  fun testSpecialBallMathieu () =
    let
      val P128 = 128
      val P256 = 256

      fun expectRBMatch (label : string, minAcc : int, b : RB.t, refStr : string) : unit =
        let
          val refRaw =
            case RB.fromString 384 refStr of
              SOME v => v
            | NONE => (Expect.fail (label ^ " bad refStr: " ^ refStr); RB.indeterminate)
          val refB = RB.addError2Exp (refRaw, IntInf.fromInt ~160)
        in
          check (label ^ "-finite (got " ^ RB.toBallString (12, b) ^ ")", RB.isFinite b);
          check (label ^ "-acc (got " ^ Int.toString (RB.relAccuracyBits b) ^ ")",
            RB.relAccuracyBits b >= minAcc);
          check (label ^ "-overlaps (got " ^ RB.toBallString (15, b) ^ ")",
            RB.overlaps (b, refB))
        end

      fun rbRat (p : int, num : int, den : int) : RB.t =
        RB.fromRational p (Rational.make (IntInf.fromInt num, IntInf.fromInt den))
    in
      (* 128-bit and 256-bit certified eigenvalues & periodic functions against 50-digit mpmath *)
      expectRBMatch ("SB.mathieuA(0, 1) 256b", 220,
        SB.mathieuA P256 (0, RB.one),
        "-0.45513860410741354823263318752888586691651984219667");
      expectRBMatch ("SB.mathieuCe(0, 1, 0.5) 256b", 200,
        SB.mathieuCe P256 (0, RB.one, rbRat (P256, 1, 2)),
        "0.50023520246109750916272934566964173714420373681447");
      expectRBMatch ("SB.mathieuA(1, 2) 128b", 110,
        SB.mathieuA P128 (1, RB.fromInt 2),
        "2.3791998804886860298038097524545323063737412904985");
      expectRBMatch ("SB.mathieuCe(1, 2, 0.7) 128b", 100,
        SB.mathieuCe P128 (1, RB.fromInt 2, rbRat (P128, 7, 10)),
        "0.8550054825263914802595156843776949960168317009443");
      expectRBMatch ("SB.mathieuA(2, 1.5) 128b", 110,
        SB.mathieuA P128 (2, rbRat (P128, 3, 2)),
        "4.7467794681153873932617516268660462372283856334483");
      expectRBMatch ("SB.mathieuCe(2, 1.5, 0.4) 128b", 100,
        SB.mathieuCe P128 (2, rbRat (P128, 3, 2), rbRat (P128, 2, 5)),
        "0.91709764067940113022227647267726773022877683203711");
      expectRBMatch ("SB.mathieuB(1, 1) 256b", 220,
        SB.mathieuB P256 (1, RB.one),
        "-0.1102488169920951699065478475465937595839652291503");
      expectRBMatch ("SB.mathieuSe(1, 1, 0.5) 256b", 200,
        SB.mathieuSe P256 (1, RB.one, rbRat (P256, 1, 2)),
        "0.36986839755591103147077965296360149871989811847869");
      expectRBMatch ("SB.mathieuB(2, 2) 128b", 110,
        SB.mathieuB P128 (2, RB.fromInt 2),
        "3.6722327064971908968673480337024166847644867558259");
      expectRBMatch ("SB.mathieuSe(2, 2, 0.7) 128b", 100,
        SB.mathieuSe P128 (2, RB.fromInt 2, rbRat (P128, 7, 10)),
        "0.90973081269408192566415589854960188983219692166468");
      expectRBMatch ("SB.mathieuB(4, 3) 128b", 110,
        SB.mathieuB P128 (4, RB.fromInt 3),
        "16.272701196217224055020952531095459101924255973658");
      expectRBMatch ("SB.mathieuSe(4, 3, 1.1) 128b", 100,
        SB.mathieuSe P128 (4, RB.fromInt 3, rbRat (P128, 11, 10)),
        "-0.76454348854174152890600524048255617733590740551219");

      (* Negative q certified check & q = 0 exact check *)
      expectRBMatch ("SB.mathieuA(1, -1.5) 128b", 110,
        SB.mathieuA P128 (1, rbRat (P128, ~3, 2)),
        "-0.73326515324347050390490129511828346533853698838868");
      check ("SB.mathieuA(3, 0) exact 9",
        RB.eq (SB.mathieuA P128 (3, RB.zero), RB.fromInt 9) = RB.SurelyTrue);
      check ("SB.mathieuB(2, 0) exact 4",
        RB.eq (SB.mathieuB P128 (2, RB.zero), RB.fromInt 4) = RB.SurelyTrue);
      Expect.raises ("SB.mathieuA negative r raises Domain", isDomainError,
        fn () => SB.mathieuA P128 (~1, RB.one));
      Expect.raises ("SB.mathieuB r=0 raises Domain", isDomainError,
        fn () => SB.mathieuB P128 (0, RB.one));
      Expect.raises ("SB.mathieuCe negative r raises Domain", isDomainError,
        fn () => SB.mathieuCe P128 (~1, RB.one, RB.zero));
      Expect.raises ("SB.mathieuSe r=0 raises Domain", isDomainError,
        fn () => SB.mathieuSe P128 (0, RB.one, RB.zero))
    end

  (* ---- 7. Verify all signature doc-comment examples & NaN/domain edges ---- *)

  fun testSigExamplesAndEdges () =
    (check ("ex erfcinv", Real.abs (Special.erfc (Special.erfcinv 0.25) - 0.25) < 1.0e~14);
     check ("ex erfi", Real.abs (Special.erfi 1.0 - 1.6504257587975428) < 1.0e~13);
     check ("ex dawson", Real.abs (Special.dawson 1.0 - 0.5380795069127684) < 1.0e~14);
     check ("ex faddeeva", Complex.abs (Complex.sub (Special.faddeeva Complex.zero, Complex.one)) < 1.0e~14);
     check ("ex regGammaPInv", Real.abs (Special.regGammaP (2.5, Special.regGammaPInv (2.5, 0.7)) - 0.7) < 1.0e~13);
     check ("ex regGammaQInv", Real.abs (Special.regGammaQ (2.5, Special.regGammaQInv (2.5, 0.3)) - 0.3) < 1.0e~13);
     check ("ex regBetaIInv", Real.abs (Special.regBetaI (2.0, 3.0, Special.regBetaIInv (2.0, 3.0, 0.6875)) - 0.6875) < 1.0e~13);
     check ("ex expIntE1", Real.abs (Special.expIntE1 1.0 - 0.21938393439552027) < 1.0e~14);
     check ("ex expIntEi", Real.abs (Special.expIntEi 1.0 - 1.8951178163559368) < 1.0e~14);
     check ("ex expIntEn", Real.abs (Special.expIntEn (2, 1.0) - (Math.exp ~1.0 - Special.expIntE1 1.0)) < 1.0e~14);
     check ("ex logIntLi", Real.abs (Special.logIntLi 2.0 - 1.0451637801174928) < 1.0e~13);
     check ("ex sinIntSi", Real.abs (Special.sinIntSi 1.0 - 0.946083070367183) < 1.0e~14);
     check ("ex cosIntCi", Real.abs (Special.cosIntCi 1.0 - 0.33740392290096813) < 1.0e~14);
     check ("ex sinhIntShi", Real.abs (Special.sinhIntShi 1.0 - 1.0572508753757285) < 1.0e~14);
     check ("ex coshIntChi", Real.abs (Special.coshIntChi 1.0 - 0.8378669409802082) < 1.0e~14);
     check ("ex fresnelS", Real.abs (Special.fresnelS 1.0 - 0.43825914739035476) < 1.0e~14);
     check ("ex fresnelC", Real.abs (Special.fresnelC 1.0 - 0.7798934003768229) < 1.0e~14);
     check ("ex lambertW0", Real.abs (Special.lambertW0 1.0 - 0.5671432904097838) < 1.0e~14);
     check ("ex lambertWm1", Real.abs (Special.lambertWm1 ~0.2 - ~2.5426413577735265) < 1.0e~13);
     check ("ex besselJ(0.5)", Real.abs (Special.besselJ (0.5, 1.0) - Math.sqrt (2.0 / Math.pi) * Math.sin 1.0) < 1.0e~13);
     check ("ex besselY(0.5)", Real.abs (Special.besselY (0.5, 1.0) + Math.sqrt (2.0 / Math.pi) * Math.cos 1.0) < 1.0e~13);
     check ("ex sphBesselJ", Real.abs (Special.sphBesselJ (0, 1.0) - Math.sin 1.0) < 1.0e~14);
     check ("ex sphBesselY", Real.abs (Special.sphBesselY (0, 1.0) + Math.cos 1.0) < 1.0e~14);
     check ("ex sphBesselI", Real.abs (Special.sphBesselI (0, 1.0) - Math.sinh 1.0) < 1.0e~14);
     check ("ex sphBesselK", Real.abs (Special.sphBesselK (0, 1.0) - 0.5 * Math.pi * Math.exp ~1.0) < 1.0e~14);
     check ("ex struveH", Real.abs (Special.struveH (0.5, 2.0) - Math.sqrt (2.0 / (Math.pi * 2.0)) * (1.0 - Math.cos 2.0)) < 1.0e~13);
     check ("ex struveL", Real.abs (Special.struveL (0.5, 2.0) - Math.sqrt (2.0 / (Math.pi * 2.0)) * (Math.cosh 2.0 - 1.0)) < 1.0e~13);
     check ("ex hyp1f1", Real.abs (Special.hyp1f1 (1.0, 1.0, 2.0) - Math.exp 2.0) < 1.0e~13);
     check ("ex hypU", Real.abs (Special.hypU (1.0, 1.0, 1.0) - Math.exp 1.0 * Special.expIntE1 1.0) < 1.0e~13);
     check ("ex hyp2f1", Real.abs (Special.hyp2f1 (1.0, 1.0, 2.0, 0.5) - 2.0 * Math.ln 2.0) < 1.0e~14);
     check ("ex mathieuCe(0,0)", Real.abs (Special.mathieuCe (0, 0.0, 0.5) - Math.sqrt 0.5) < 1.0e~14);
     check ("ex mathieuSe(1,0)", Real.abs (Special.mathieuSe (1, 0.0, 0.5) - Math.sin 0.5) < 1.0e~14);
     check ("ex sphericalHarmonic(0,0)",
       Complex.abs (Complex.sub (Special.sphericalHarmonic (0, 0, 0.5, 0.5), Complex.fromReal (0.5 / Math.sqrt Math.pi))) < 1.0e~14);
     check ("ex jacobiP=legendreP", Real.abs (Special.jacobiP (2, 0.0, 0.0, 0.5) - Special.legendreP (2, 0.5)) < 1.0e~14);
     check ("NaN propagation",
       Real.isNan (Special.expIntE1 nan)
       andalso Real.isNan (Special.erfcinv nan)
       andalso Real.isNan (Special.lambertW0 ~1.0)
       andalso Real.isNan (Special.lambertWm1 0.1)
       andalso Real.isNan (Special.besselY (0.0, ~1.0))
       andalso Real.isNan (Special.ellipK 2.0)
       andalso Real.isNan (Special.dilog 2.0)
       andalso Real.isNan (Special.mathieuB (0, 1.0))
       andalso Real.isNan (Special.chebyshevT (~1, 0.5))))

  val tests =
    Test.describe "math/float/special_nag"
      [Test.it "s13-s20-integrals" testS13S20,
       Test.it "s14-s15-lambert-elementary" testS14S15Lambert,
       Test.it "s17-s18-s19-airy-bessel-hankel-kelvin-struve" testS17S18S19,
       Test.it "s21-carlson-legendre-jacobi" testS21,
       Test.it "s22-hypergeom-mathieu-orthpoly-zeta-dilog" testS22,
       Test.it "special-ball-certified-mathieu" testSpecialBallMathieu,
       Test.it "sig-examples-and-edges" testSigExamplesAndEdges]
end

structure SpecialNagTestsMain =
  Main (struct val name = "math/float/special_nag" val tests = SpecialNagTests.tests end)
val () = SpecialNagTestsMain.main ()
