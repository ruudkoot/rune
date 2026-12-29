(* libraries: test/unit rational random math/algebra math/realinf math/ncalg compat/pari *)
(* M31 Part A black-box acceptance tests for lib/compat/pari:
   Complete Pari facade across all upper-domain families (algebras, number
   fields & CFT, elliptic & hyperelliptic curves, modular forms & symbols,
   motivic L-functions & hypergeometric motives, member accessors, errors). *)

structure PariUpperTest =
struct
  structure PG = PariGen
  structure P = Pari

  val ctx0 : PG.ctx = PG.defaultCtx

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun gi (n : int) : PG.gen = PG.GInt (z n)

  fun gq (n : int, d : int) : PG.gen =
    let
      val r = Rational.make (z n, z d)
    in
      if Rational.isInt r then PG.GInt (Rational.num r)
      else PG.GFrac r
    end

  fun gs (s : string) : PG.gen = PG.GStr s

  fun gv (xs : PG.gen list) : PG.gen = PG.GVec (Vector.fromList xs)

  fun gc (xs : PG.gen list) : PG.gen = PG.GCol (Vector.fromList xs)

  fun gm (rows : PG.gen list list) : PG.gen =
    PG.GMat (Vector.fromList (List.map Vector.fromList rows))

  fun gpol (v : string, cs : PG.gen list) : PG.gen =
    PG.GPol (v, Vector.fromList cs)

  fun gp (s : string) : PG.gen = PG.parseGen (ctx0, s)

  fun gsub (c : PG.ctx, a : PG.gen, b : PG.gen) : PG.gen =
    P.eval c [PG.GPol ("__t", Vector.fromList [a, gi (~1)]), b]

  fun runAllChecks (checks : (string * (unit -> unit)) list) : unit =
    let
      val errs = ref ([] : string list)
      fun runOne (lbl, th) =
        (th ()
         handle MathError.Error {oper, msg, ...} =>
                  errs := (lbl ^ " raised MathError (" ^ oper ^ "): " ^ msg) :: !errs
              | exn =>
                  if exnName exn = "Failure" then
                    errs := (lbl ^ ": " ^ exnMessage exn) :: !errs
                  else
                    errs := (lbl ^ " raised " ^ exnName exn ^ ": " ^ exnMessage exn) :: !errs)
      val () = List.app runOne checks
    in
      case List.rev (!errs) of
          [] => ()
        | xs => Expect.fail (String.concatWith "; " xs)
    end

  fun expectGen (label : string, expected : PG.gen, actual : PG.gen) : unit =
    if PG.equal (expected, actual) then
      Expect.that (label, true)
    else
      Expect.fail
        (label ^ ": expected " ^ PG.formatGen (ctx0, expected) ^
         " (" ^ PG.typeName expected ^ "), got " ^
         PG.formatGen (ctx0, actual) ^ " (" ^ PG.typeName actual ^ ")")

  fun expectParsed (label : string, expr : string, actual : PG.gen) : unit =
    expectGen (label, gp expr, actual)

  fun expectType (label : string, expectedType : string, g : PG.gen) : unit =
    Expect.eq (fn s => s) (label ^ "-type", expectedType, fn () => PG.typeName g)

  fun expectLenGe (label : string, minLen : int, g : PG.gen) : unit =
    case P.length ctx0 [g] of
        PG.GInt k =>
          Expect.that
            (label ^ " (len=" ^ IntInf.toString k ^ " >= " ^ Int.toString minLen ^ ")",
             IntInf.>= (k, z minLen))
      | other =>
          Expect.fail (label ^ ": length returned " ^ PG.formatGen (ctx0, other))

  fun expectRealNear (c : PG.ctx, label : string, expected : PG.gen, actual : PG.gen, tolStr : string) : unit =
    let
      val diff = P.abs c [gsub (c, actual, expected)]
      val tol = PG.parseGen (c, tolStr)
    in
      case P.cmp c [diff, tol] of
          PG.GInt k =>
            if IntInf.< (k, z 0) then Expect.that (label, true)
            else Expect.fail
              (label ^ ": diff " ^ PG.formatGen (c, diff) ^
               " >= tol " ^ tolStr ^ " (got " ^ PG.formatGen (c, actual) ^
               ", expected " ^ PG.formatGen (c, expected) ^ ")")
        | other =>
            Expect.fail (label ^ ": cmp returned " ^ PG.formatGen (c, other))
    end

  fun expectComplexNear (c : PG.ctx, label : string, expected : PG.gen, actual : PG.gen, tolStr : string) : unit =
    let
      val diff = P.abs c [gsub (c, actual, expected)]
      val tol = PG.parseGen (c, tolStr)
    in
      case P.cmp c [diff, tol] of
          PG.GInt k =>
            if IntInf.< (k, z 0) then Expect.that (label, true)
            else Expect.fail
              (label ^ ": |diff| " ^ PG.formatGen (c, diff) ^
               " >= tol " ^ tolStr ^ " (got " ^ PG.formatGen (c, actual) ^
               ", expected " ^ PG.formatGen (c, expected) ^ ")")
        | other =>
            Expect.fail (label ^ ": cmp returned " ^ PG.formatGen (c, other))
    end

  fun expectRealVecNear (c : PG.ctx, label : string, expected : int list, actual : PG.gen, tolStr : string) : unit =
    case P.length c [actual] of
        PG.GInt k =>
          let
            val n = List.length expected
            fun checkIdx (i, e) =
              expectRealNear (c, label ^ "[" ^ Int.toString (i + 1) ^ "]",
                gi e, P.component c [actual, gi (i + 1)], tolStr)
            fun loop (_, []) = ()
              | loop (i, e :: es) = (checkIdx (i, e); loop (i + 1, es))
          in
            Expect.eq IntInf.toString (label ^ "-len", z n, fn () => k);
            loop (0, expected)
          end
      | other =>
          Expect.fail (label ^ ": length returned " ^ PG.formatGen (c, other))

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun expectAnyMathError (label : string, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error _ => true | _ => false,
       f)

  (* ---- 1. Algebras (AssocAlg & CsAlg) ---- *)

  fun testAlgebras () =
    let
      (* Associative algebra Q[i] via multiplication tables *)
      val mId2 = gp "[1, 0; 0, 1]"
      val mI2 = gp "[0, -1; 1, 0]"
      val mtQi = gv [mId2, mI2]
      val alQi = P.algtableinit ctx0 [mtQi]
      val x1 = gc [gi 1, gi 2]
      val x2 = gc [gi 3, gi 4]

      (* Non-semisimple algebra Q[eps]/(eps^2) *)
      val alDual = P.algtableinit ctx0 [gv [mId2, gp "[0, 0; 1, 0]"]]

      (* Group algebra Q[C_3] *)
      val galC3 = P.galoisinit ctx0 [gp "x^3 - 3*x - 1"]
      val algC3 = P.alggroup ctx0 [galC3]

      (* Central simple algebra (-1, -1)_Q *)
      val nfQ = P.nfinit ctx0 [gp "y"]
      val csa = P.alginit ctx0 [nfQ, gv [gi ~1, gi ~1]]
      val pr2 = P.component ctx0 [P.idealprimedec ctx0 [nfQ, gi 2], gi 1]
      val pr3 = P.component ctx0 [P.idealprimedec ctx0 [nfQ, gi 3], gi 1]
      val csaElt = P.algbasistoalg ctx0 [csa, gc [gi 1, gi 1, gi 0, gi 0]]
      val csaInv = P.alginv ctx0 [csa, csaElt]
    in
      runAllChecks
        [("alg-type-table", fn () => expectGen ("alg-type-table", gi 1, P.algtype ctx0 [alQi])),
         ("alg-dim-2", fn () => expectGen ("alg-dim-2", gi 2, P.algdim ctx0 [alQi])),
         ("alg-char-0", fn () => expectGen ("alg-char-0", gi 0, P.algchar ctx0 [alQi])),
         ("alg-isassoc", fn () => expectGen ("alg-isassoc", gi 1, P.algisassociative ctx0 [mtQi])),
         ("alg-iscomm", fn () => expectGen ("alg-iscomm", gi 1, P.algiscommutative ctx0 [alQi])),
         ("alg-issimple", fn () => expectGen ("alg-issimple", gi 1, P.algissimple ctx0 [alQi])),
         ("alg-isss", fn () => expectGen ("alg-isss", gi 1, P.algissemisimple ctx0 [alQi])),
         ("alg-isdiv", fn () => expectGen ("alg-isdiv", gi 1, P.algisdivision ctx0 [alQi])),
         ("alg-multable-len", fn () => expectGen ("alg-multable-len", gi 2, P.length ctx0 [P.algmultable ctx0 [alQi]])),
         ("alg-add", fn () => expectParsed ("alg-add", "[4, 6]~", P.algadd ctx0 [alQi, x1, x2])),
         ("alg-sub", fn () => expectParsed ("alg-sub", "[-2, -2]~", P.algsub ctx0 [alQi, x1, x2])),
         ("alg-neg", fn () => expectParsed ("alg-neg", "[-1, -2]~", P.algneg ctx0 [alQi, x1])),
         ("alg-mul", fn () => expectParsed ("alg-mul", "[-5, 10]~", P.algmul ctx0 [alQi, x1, x2])),
         ("alg-sqr", fn () => expectParsed ("alg-sqr", "[-3, 4]~", P.algsqr ctx0 [alQi, x1])),
         ("alg-pow", fn () => expectParsed ("alg-pow", "[-3, 4]~", P.algpow ctx0 [alQi, x1, gi 2])),
         ("alg-isinv", fn () => expectGen ("alg-isinv", gi 1, P.algisinv ctx0 [alQi, x1])),
         ("alg-inv", fn () => expectParsed ("alg-inv", "[1/5, -2/5]~", P.alginv ctx0 [alQi, x1])),
         ("alg-divl", fn () => expectParsed ("alg-divl", "[1, -2]~", P.algdivl ctx0 [alQi, x1, gc [gi 5, gi 0]])),
         ("alg-divr", fn () => expectParsed ("alg-divr", "[1, -2]~", P.algdivr ctx0 [alQi, gc [gi 5, gi 0], x1])),
         ("alg-poleval", fn () => expectParsed ("alg-poleval", "[0, 0]~", P.algpoleval ctx0 [alQi, gp "x^2 - 2*x + 5", x1])),
         ("alg-tomatrix", fn () => expectParsed ("alg-tomatrix", "[1, -2; 2, 1]", P.algtomatrix ctx0 [alQi, x1])),
         ("alg-norm", fn () => expectGen ("alg-norm", gi 5, P.algnorm ctx0 [alQi, x1])),
         ("alg-trace", fn () => expectGen ("alg-trace", gi 2, P.algtrace ctx0 [alQi, x1])),
         ("alg-charpoly", fn () => expectParsed ("alg-charpoly", "x^2 - 2*x + 5", P.algcharpoly ctx0 [alQi, x1])),
         ("alg-center", fn () => expectParsed ("alg-center", "[2, 2]", P.matsize ctx0 [P.algcenter ctx0 [alQi]])),
         ("alg-dual-not-ss", fn () => expectGen ("alg-dual-not-ss", gi 0, P.algissemisimple ctx0 [alDual])),
         ("alg-dual-rad", fn () => expectParsed ("alg-dual-rad", "[0; 1]", P.algradical ctx0 [alDual])),
         ("alg-dual-subalg", fn () =>
           let val sa = P.algsubalg ctx0 [alDual, gp "[0; 1]"]
           in
             expectGen ("alg-dual-subalg-dim", gi 2, P.algdim ctx0 [P.component ctx0 [sa, gi 1]]);
             expectParsed ("alg-dual-subalg-inc", "[2, 2]", P.matsize ctx0 [P.component ctx0 [sa, gi 2]])
           end),
         ("alg-dual-quotient", fn () =>
           let val qa = P.algquotient ctx0 [alDual, gp "[0; 1]"]
           in
             expectGen ("alg-dual-quotient-dim", gi 1, P.algdim ctx0 [P.component ctx0 [qa, gi 1]]);
             expectParsed ("alg-dual-quotient-proj", "[1, 2]", P.matsize ctx0 [P.component ctx0 [qa, gi 2]])
           end),
         ("alg-dual-simpledec", fn () =>
           let val sd = P.algsimpledec ctx0 [alDual]
           in
             expectParsed ("alg-dual-simpledec-rad", "[0; 1]", P.component ctx0 [sd, gi 1]);
             expectGen ("alg-dual-simpledec-facs", gi 1, P.length ctx0 [P.component ctx0 [sd, gi 2]])
           end),
         ("alg-qi-isisom", fn () => expectParsed ("alg-qi-isisom", "[2, 2]", P.matsize ctx0 [P.algisisom ctx0 [alQi, alQi]])),
         ("alg-group-dim", fn () => expectGen ("alg-group-dim", gi 3, P.algdim ctx0 [algC3])),
         ("alg-groupcenter", fn () => expectGen ("alg-groupcenter-dim", gi 3,
           P.algdim ctx0 [P.alggroupcenter ctx0 [galC3]])),

         (* CsAlg checks on (-1, -1)_Q *)
         ("csa-degree", fn () => expectGen ("csa-degree", gi 2, P.algdegree ctx0 [csa])),
         ("csa-disc", fn () => expectGen ("csa-disc", gi ~64, P.algdisc ctx0 [csa])),
         ("csa-index", fn () => expectGen ("csa-index", gi 2, P.algindex ctx0 [csa])),
         ("csa-issplit", fn () => expectGen ("csa-issplit", gi 0, P.algissplit ctx0 [csa])),
         ("csa-isdiv", fn () => expectGen ("csa-isdiv", gi 1, P.algisdivision ctx0 [csa])),
         ("csa-isquat", fn () =>
           Expect.that ("csa-isquat-truthy",
             not (PG.equal (P.algisquatalg ctx0 [csa], gi 0)))),
         ("csa-hassef", fn () => expectLenGe ("csa-hassef", 1, P.alghassef ctx0 [csa])),
         ("csa-hassei", fn () => expectLenGe ("csa-hassei", 1, P.alghassei ctx0 [csa])),
         ("csa-hasse-p2", fn () => expectGen ("csa-hasse-p2", gq (1, 2), P.alghasse ctx0 [csa, pr2])),
         ("csa-isram-p2", fn () => expectGen ("csa-isram-p2", gi 1, P.algisramified ctx0 [csa, pr2])),
         ("csa-isram-p3", fn () => expectGen ("csa-isram-p3", gi 0, P.algisramified ctx0 [csa, pr3])),
         ("csa-ramplaces", fn () => expectGen ("csa-ramplaces", gi 2, P.length ctx0 [P.algramifiedplaces ctx0 [csa]])),
         ("csa-basis-size", fn () => expectParsed ("csa-basis-size", "[4, 4]", P.matsize ctx0 [P.algbasis ctx0 [csa]])),
         ("csa-invbasis-size", fn () => expectParsed ("csa-invbasis-size", "[4, 4]", P.matsize ctx0 [P.alginvbasis ctx0 [csa]])),
         ("csa-algtobasis-rt", fn () =>
           expectParsed ("csa-algtobasis-rt", "[1, 1, 0, 0]~", P.algalgtobasis ctx0 [csa, csaElt])),
         ("csa-eltfromnf", fn () =>
           expectGen ("csa-eltfromnf-trace", gi 6, P.algtrace ctx0 [csa, P.algeltfromnf ctx0 [csa, gi 3]])),
         ("csa-norm-inv", fn () =>
           expectGen ("csa-norm-inv", gi 1, P.algnorm ctx0 [csa, P.algmul ctx0 [csa, csaElt, csaInv]])),
         ("csa-trace-inv", fn () =>
           expectGen ("csa-trace-inv", gi 2, P.algtrace ctx0 [csa, P.algmul ctx0 [csa, csaElt, csaInv]])),
         ("csa-norm-mul", fn () =>
           let
             val n1 = P.algnorm ctx0 [csa, csaElt]
             val n2 = P.algnorm ctx0 [csa, csaInv]
           in
             expectGen ("csa-norm-mul", gi 1, P.eval ctx0 [gpol ("t", [gi 0, n1]), n2])
           end)]
    end

  (* ---- 2. Number Fields, Ideals, Bnf, Bnr, Rnf, Galois, GChar, Thue, NfList ---- *)

  fun testNfAndIdeals () =
    let
      val p23 = gp "y^2 + 23"
      val nf23 = P.nfinit ctx0 [p23]
      val pr2 = P.idealprimedec ctx0 [nf23, gi 2]
      val p1 = P.component ctx0 [pr2, gi 1]
      val p2 = P.component ctx0 [pr2, gi 2]
      val id1 = P.idealhnf ctx0 [nf23, p1]
      val id2 = P.idealhnf ctx0 [nf23, p2]
      val id1Pow3 = P.idealpow ctx0 [nf23, id1, gi 3]
    in
      runAllChecks
        [("nf-disc", fn () => expectGen ("nf-disc", gi ~23, P.nfdisc ctx0 [gp "x^2 + 23"])),
         ("nf-basis-len", fn () => expectGen ("nf-basis-len", gi 2, P.length ctx0 [P.nfbasis ctx0 [gp "x^2 + 23"]])),
         ("nf-m-disc", fn () => expectGen ("nf-m-disc", gi ~23, P.m_disc ctx0 nf23)),
         ("nf-m-sign", fn () => expectParsed ("nf-m-sign", "[0, 1]", P.m_sign ctx0 nf23)),
         ("nf-m-r1", fn () => expectGen ("nf-m-r1", gi 0, P.m_r1 ctx0 nf23)),
         ("nf-m-r2", fn () => expectGen ("nf-m-r2", gi 1, P.m_r2 ctx0 nf23)),
         ("nf-m-index", fn () => expectGen ("nf-m-index", gi 2, P.m_index ctx0 nf23)),
         ("nf-m-zk-len", fn () => expectGen ("nf-m-zk-len", gi 2, P.length ctx0 [P.m_zk ctx0 nf23])),
         ("nf-certify", fn () => expectParsed ("nf-certify", "[]", P.nfcertify ctx0 [nf23])),
         ("nf-roots", fn () => expectGen ("nf-roots", gi 2, P.length ctx0 [P.nfroots ctx0 [nf23, gp "x^2 + 23"]])),
         ("nf-factor", fn () => expectParsed ("nf-factor", "[2, 2]", P.matsize ctx0 [P.nffactor ctx0 [nf23, gp "x^2 + 23"]])),
         ("nf-elt-norm", fn () => expectGen ("nf-elt-norm", gi 23, P.nfeltnorm ctx0 [nf23, gp "y"])),
         ("nf-elt-trace", fn () => expectGen ("nf-elt-trace", gi 0, P.nfelttrace ctx0 [nf23, gp "y"])),
         ("nf-elt-mul", fn () =>
           let
             val res = P.nfbasistoalg ctx0 [nf23, P.nfeltmul ctx0 [nf23, gp "y", gp "y"]]
           in
             expectType ("nf-elt-mul", "t_POLMOD", res);
             Expect.eq (fn s => s) ("nf-elt-mul-fmt", "Mod(-23, y^2 + 23)", fn () => PG.formatGen (ctx0, res))
           end),
         ("nf-galoisconj", fn () => expectGen ("nf-galoisconj", gi 2, P.length ctx0 [P.nfgaloisconj ctx0 [nf23]])),
         ("ideal-primedec", fn () => expectGen ("ideal-primedec", gi 2, P.length ctx0 [pr2])),
         ("ideal-norm", fn () => expectGen ("ideal-norm", gi 2, P.idealnorm ctx0 [nf23, id1])),
         ("ideal-add", fn () => expectParsed ("ideal-add", "[1, 0; 0, 1]", P.idealadd ctx0 [nf23, id1, id2])),
         ("ideal-mul", fn () => expectParsed ("ideal-mul", "[2, 0; 0, 2]", P.idealmul ctx0 [nf23, id1, id2])),
         ("ideal-intersect", fn () => expectParsed ("ideal-intersect", "[2, 0; 0, 2]", P.idealintersect ctx0 [nf23, id1, id2])),
         ("ideal-val", fn () => expectGen ("ideal-val", gi 3, P.idealval ctx0 [nf23, id1Pow3, p1])),
         ("ideal-twoelt", fn () => expectGen ("ideal-twoelt", gi 2, P.length ctx0 [P.idealtwoelt ctx0 [nf23, id1]]))]
    end

  fun testBnfAndBnr () =
    let
      val p23 = gp "y^2 + 23"
      val bnf23 = P.bnfinit ctx0 [p23]
      val nf23 = P.m_nf ctx0 bnf23
      val pr2 = P.idealprimedec ctx0 [nf23, gi 2]
      val p1 = P.component ctx0 [pr2, gi 1]
      val id1 = P.idealhnf ctx0 [nf23, p1]
      val id1Pow3 = P.idealpow ctx0 [nf23, id1, gi 3]
      val bnf10 = P.bnfinit ctx0 [gp "y^2 - 10"]
      val fu10 = P.m_fu ctx0 bnf10
      val bnr23 = P.bnrinit ctx0 [bnf23, gi 1, gi 1]
    in
      runAllChecks
        [("bnf-certify", fn () => expectGen ("bnf-certify", gi 1, P.bnfcertify ctx0 [bnf23])),
         ("bnf-clgp-no", fn () =>
           (expectGen ("bnf-no", gi 3, P.m_no ctx0 bnf23);
            expectGen ("bnf-clgp-1", gi 3, P.component ctx0 [P.m_clgp ctx0 bnf23, gi 1]))),
         ("bnf-clgp-cyc", fn () =>
           (expectParsed ("bnf-cyc", "[3]", P.m_cyc ctx0 bnf23);
            expectParsed ("bnf-clgp-2", "[3]", P.component ctx0 [P.m_clgp ctx0 bnf23, gi 2]))),
         ("bnf-tu-order", fn () => expectGen ("bnf-tu-order", gi 2, P.component ctx0 [P.m_tu ctx0 bnf23, gi 1])),
         ("bnf-isprincipal-p1p3", fn () => expectParsed ("bnf-isprincipal-p1p3", "[0]~",
           P.bnfisprincipal ctx0 [bnf23, id1Pow3, gi 0])),
         ("bnf-isprincipal-p1-nonzero", fn () =>
           Expect.that ("bnf-isprincipal-p1-nonzero",
             not (PG.equal (P.bnfisprincipal ctx0 [bnf23, id1, gi 0], gp "[0]~")))),
         ("bnf-fu-len", fn () => expectGen ("bnf-fu-len", gi 1, P.length ctx0 [fu10])),
         ("bnf-reg", fn () => expectRealNear (ctx0, "bnf-reg-10",
           gp "1.8184464592320668", P.m_reg ctx0 bnf10, "1e-12")),
         ("bnf-bnfunits", fn () => expectLenGe ("bnf-bnfunits", 1, P.bnfunits ctx0 [bnf10])),
         ("bnf-isunit-fu", fn () =>
           Expect.that ("bnf-isunit-fu",
             not (PG.equal (P.length ctx0 [P.bnfisunit ctx0 [bnf10, P.component ctx0 [fu10, gi 1]]], gi 0)))),
         ("bnf-isunit-nonunit", fn () =>
           expectGen ("bnf-isunit-nonunit", gi 0, P.length ctx0 [P.bnfisunit ctx0 [bnf10, gc [gi 1, gi 1]]])),
         ("quadclassunit-m23", fn () =>
           let val qc = P.quadclassunit ctx0 [gi ~23]
           in
             expectLenGe ("quadclassunit-len", 3, qc);
             expectGen ("quadclassunit-h", gi 3, P.component ctx0 [qc, gi 1]);
             expectParsed ("quadclassunit-cyc", "[3]", P.component ctx0 [qc, gi 2])
           end),
         ("bnr-classno", fn () => expectGen ("bnr-classno", gi 3, P.bnrclassno ctx0 [bnf23, gi 1])),
         ("bnr-no", fn () => expectGen ("bnr-no", gi 3, P.m_no ctx0 bnr23)),
         ("bnr-cyc", fn () => expectParsed ("bnr-cyc", "[3]", P.m_cyc ctx0 bnr23)),
         ("bnr-gen", fn () => expectGen ("bnr-gen-len", gi 1, P.length ctx0 [P.m_gen ctx0 bnr23])),
         ("bnr-conductor", fn () => expectType ("bnr-conductor", "t_VEC", P.bnrconductor ctx0 [bnr23]))]
    end

  fun testRnf () =
    let
      val nfI = P.nfinit ctx0 [gp "y^2 + 1"]
      val rnf = P.rnfinit ctx0 [nfI, gp "x^2 - 2"]
    in
      runAllChecks
        [("rnf-disc", fn () => expectParsed ("rnf-disc", "[4, 2]", P.rnfdisc ctx0 [nfI, gp "x^2 - 2"])),
         ("rnf-polredabs-deg", fn () => expectGen ("rnf-polredabs-deg", gi 2,
           P.poldegree ctx0 [P.rnfpolredabs ctx0 [nfI, gp "x^2 - 2"]])),
         ("rnf-equation-deg", fn () => expectGen ("rnf-equation-deg", gi 4,
           P.poldegree ctx0 [P.rnfequation ctx0 [nfI, gp "x^2 - 2"]])),
         ("rnf-isabelian", fn () => expectGen ("rnf-isabelian", gi 1, P.rnfisabelian ctx0 [nfI, gp "x^2 - 2"])),
         ("rnf-m-pol", fn () => expectGen ("rnf-m-pol", gi 2, P.poldegree ctx0 [P.m_pol ctx0 rnf]))]
    end

  fun testGaloisAndGChar () =
    let
      val pC5 = gp "x^5 + x^4 - 4*x^3 - 3*x^2 + 3*x + 1"
      val gal5 = P.galoisinit ctx0 [pC5]
      val bnfQi = P.bnfinit ctx0 [gp "y^2 + 1"]
      val gcQi = P.gcharinit ctx0 [bnfQi, gi 1]
      val algMat = P.gcharalgebraic ctx0 [gcQi]
      val chiVec = P.gcharalgebraic ctx0 [gcQi, gv [gv [gi 4, gi 0]]]
      val chiQi = P.component ctx0 [chiVec, gi 1]
      val prQi5 = P.component ctx0 [P.idealprimedec ctx0 [bnfQi, gi 5], gi 1]
      val cnd = P.gcharconductor ctx0 [gcQi, chiQi]
      val ev = P.gchareval ctx0 [gcQi, chiQi, prQi5]
      val th = P.thueinit ctx0 [gp "x^3 - 2"]
      val thSols = P.thue ctx0 [th, gi 1]
    in
      runAllChecks
        [("galois-identify", fn () => expectParsed ("galois-identify", "[5, 1]", P.galoisidentify ctx0 [gal5])),
         ("galois-order", fn () => expectGen ("galois-order", gi 5, P.galoisorder ctx0 [gal5])),
         ("galois-isabelian", fn () =>
           Expect.that ("galois-isabelian",
             not (PG.equal (P.galoisisabelian ctx0 [gal5], gi 0)))),
         ("galois-export", fn () =>
           let val s = P.galoisexport ctx0 [gal5]
           in
             expectType ("galois-export", "t_STR", s);
             Expect.that ("galois-export-prefix",
               String.isPrefix "Group(" (PG.formatGen (ctx0, s)) orelse
               (case s of PG.GStr txt => String.isPrefix "Group(" txt | _ => false))
           end),
         ("polgalois-x3m2", fn () => expectParsed ("polgalois-x3m2", "[6, -1, 1, \"S3\"]", P.polgalois ctx0 [gp "x^3 - 2"])),
         ("gchar-alg-mat", fn () => expectType ("gchar-alg-mat", "t_MAT", algMat)),
         ("gchar-cond", fn () => expectParsed ("gchar-cond", "[1, 0; 0, 1]", cnd)),
         ("gchar-eval-abs", fn () => expectRealNear (ctx0, "gchar-eval-abs", gi 25, P.abs ctx0 [ev], "1e-12")),
         ("thue-x3m2-1", fn () => expectParsed ("thue-x3m2-1", "[[-1, -1], [1, 0]]", thSols)),
         ("polsubcyclo-7-3", fn () => expectParsed ("polsubcyclo-7-3", "x^3 + x^2 - 2*x - 1", P.polsubcyclo ctx0 [gi 7, gi 3])),
         ("nflist-c3", fn () => expectGen ("nflist-c3-len", gi 5, P.length ctx0 [P.nflist ctx0 [gs "C3", gv [gi 1, gi 1000]]]))]
    end

  (* ---- 3. Elliptic & Hyperelliptic Curves ---- *)

  fun testEll11a1 () =
    let
      val c = PG.withBitPrec (ctx0, 128)
      val e11 = P.ellinit c [gv [gi 0, gi ~1, gi 1, gi ~10, gi ~20]]
      val eNonMin = P.ellinit c [gv [gi 0, gi 0, gi 0, gi 16, gi 0]]
      val eMin = P.ellminimalmodel c [eNonMin]
    in
      runAllChecks
        [("ell-m-a1", fn () => expectGen ("ell-m-a1", gi 0, P.m_a1 c e11)),
         ("ell-m-a2", fn () => expectGen ("ell-m-a2", gi ~1, P.m_a2 c e11)),
         ("ell-m-a3", fn () => expectGen ("ell-m-a3", gi 1, P.m_a3 c e11)),
         ("ell-m-a4", fn () => expectGen ("ell-m-a4", gi ~10, P.m_a4 c e11)),
         ("ell-m-a6", fn () => expectGen ("ell-m-a6", gi ~20, P.m_a6 c e11)),
         ("ell-m-disc", fn () => expectGen ("ell-m-disc", gi ~161051, P.m_disc c e11)),
         ("ell-m-j", fn () => expectGen ("ell-m-j", gq (~122023936, 161051), P.m_j c e11)),
         ("ell-m-omega", fn () => expectGen ("ell-m-omega-len", gi 2, P.length c [P.m_omega c e11])),
         ("ell-m-eta", fn () => expectGen ("ell-m-eta-len", gi 2, P.length c [P.m_eta c e11])),
         ("ell-m-area", fn () => expectType ("ell-m-area", "t_REAL", P.m_area c e11)),
         ("ell-ap-2", fn () => expectGen ("ell-ap-2", gi ~2, P.ellap c [e11, gi 2])),
         ("ell-ap-5", fn () => expectGen ("ell-ap-5", gi 1, P.ellap c [e11, gi 5])),
         ("ell-ak-6", fn () => expectGen ("ell-ak-6", gi 2, P.ellak c [e11, gi 6])),
         ("ell-an-6", fn () => expectParsed ("ell-an-6", "[1, -2, -1, 2, 1, 2]", P.ellan c [e11, gi 6])),
         ("ell-tors-11", fn () =>
           let
             val ts = P.elltors c [e11]
             val genPt = P.component c [P.component c [ts, gi 3], gi 1]
           in
             expectGen ("ell-tors-order", gi 5, P.component c [ts, gi 1]);
             expectParsed ("ell-tors-cyc", "[5]", P.component c [ts, gi 2]);
             expectGen ("ell-tors-oncurve", gi 1, P.ellisoncurve c [e11, genPt]);
             expectGen ("ell-tors-pt-order", gi 5, P.ellorder c [e11, genPt]);
             expectParsed ("ell-tors-5P", "[0]", P.ellmul c [e11, genPt, gi 5])
           end),
         ("ell-globalred-11", fn () => expectGen ("ell-globalred-11", gi 11,
           P.component c [P.ellglobalred c [e11], gi 1])),
         ("ell-minimalmodel", fn () =>
           (expectGen ("ell-min-a4", gi 1, P.m_a4 c eMin);
            expectGen ("ell-min-a6", gi 0, P.m_a6 c eMin))),
         ("ell-periods", fn () => expectGen ("ell-periods-len", gi 2, P.length c [P.ellperiods c [e11]])),
         ("ell-L1-11", fn () => expectRealNear (c, "ell-L1-11",
           gp "0.2538418608559106843377589233509", P.ellL1 c [e11], "1e-12")),
         ("ell-rootno-11", fn () => expectGen ("ell-rootno-11", gi 1, P.ellrootno c [e11])),
         ("ell-padicL-11-p3", fn () => expectParsed ("ell-padicL-11-p3",
           "2 + 3 + 3^2 + 2*3^3 + O(3^4)", P.ellpadicL c [e11, gi 3, gi 4])),
         ("ell-padicbsd-11-p3", fn () => expectGen ("ell-padicbsd-rank", gi 0,
           P.component c [P.ellpadicbsd c [e11, gi 3, gi 4], gi 1])),
         ("ell-weilcurve-11", fn () => expectLenGe ("ell-weilcurve-11", 1, P.ellweilcurve c [e11]))]
    end

  fun testEll37a1AndHyperell () =
    let
      val c = PG.withBitPrec (ctx0, 128)
      val e37 = P.ellinit c [gv [gi 0, gi 0, gi 1, gi ~1, gi 0]]
      val p0 = gv [gi 0, gi 0]
      val eF13 = P.ellinit c [gv [gp "Mod(0, 13)", gp "Mod(0, 13)", gp "Mod(0, 13)", gp "Mod(1, 13)", gp "Mod(1, 13)"]]
      val ellCnt = ref 0
      val hG2 = gv [gp "x^5 + x^4", gp "x^3 + x + 1"]
      val hG2F3 = gv [gp "Mod(1, 3)*(x^5 + x^4)", gp "Mod(1, 3)*(x^3 + x + 1)"]
    in
      P.forell c [gi 11, gi 14] (fn _ => ellCnt := !ellCnt + 1);
      runAllChecks
        [("ell-isoncurve", fn () => expectGen ("ell-isoncurve", gi 1, P.ellisoncurve c [e37, p0])),
         ("ell-ordinate", fn () =>
           let
             val ys = P.ellordinate c [e37, gi 0]
             val y1 = P.component c [ys, gi 1]
             val y2 = P.component c [ys, gi 2]
           in
             expectGen ("ell-ordinate-len", gi 2, P.length c [ys]);
             expectGen ("ell-ordinate-on1", gi 1, P.ellisoncurve c [e37, gv [gi 0, y1]]);
             expectGen ("ell-ordinate-on2", gi 1, P.ellisoncurve c [e37, gv [gi 0, y2]]);
             Expect.that ("ell-ordinate-distinct", not (PG.equal (y1, y2)))
           end),
         ("ell-add", fn () => expectParsed ("ell-add", "[1, 0]", P.elladd c [e37, p0, p0])),
         ("ell-mul-3", fn () => expectParsed ("ell-mul-3", "[-1, -1]", P.ellmul c [e37, p0, gi 3])),
         ("ell-rank-37", fn () => expectGen ("ell-rank-37", gi 1,
           P.component c [P.ellanalyticrank c [e37], gi 1])),
         ("ell-rootno-37", fn () => expectGen ("ell-rootno-37", gi ~1, P.ellrootno c [e37])),
         ("ell-heegner-37", fn () => expectGen ("ell-heegner-37-on", gi 1,
           P.ellisoncurve c [e37, P.ellheegner c [e37]])),
         ("ell-card-f13-pos", fn () =>
           Expect.that ("ell-card-f13-pos",
             case PG.toIntOpt (P.ellcard c [eF13]) of SOME k => IntInf.> (k, z 0) | NONE => false)),
         ("ell-forell-11-14", fn () => Expect.that ("ell-forell-11-14", !ellCnt >= 1)),
         ("hyperell-charpoly-f3", fn () => expectParsed ("hyperell-charpoly-f3",
           "x^4 + 2*x^3 + x^2 + 6*x + 9", P.hyperellcharpoly c [hG2F3])),
         ("genus2red-169", fn () => expectGen ("genus2red-169", gi 169,
           P.component c [P.genus2red c [hG2], gi 1])),
         ("genus2igusa", fn () => expectLenGe ("genus2igusa", 4, P.genus2igusa c [hG2]))]
    end

  (* ---- 4. Modular Forms & Modular Symbols ---- *)

  fun testModFormCore () =
    let
      val c = PG.withBitPrec (ctx0, 96)
      val s12 = P.mfinit c [gv [gi 1, gi 12], gi 0]
      val fDelta = P.mfDelta c []
      val s11 = P.mfinit c [gv [gi 11, gi 2], gi 0]
      val f11 = P.component c [P.mfeigenbasis c [s11], gi 1]
      val at11 = P.mfatkininit c [s11, gi 11]
    in
      runAllChecks
        [("mf-dim-s12", fn () => expectGen ("mf-dim-s12", gi 1, P.mfdim c [gv [gi 1, gi 12], gi 0])),
         ("mf-dim-m12", fn () => expectGen ("mf-dim-m12", gi 2, P.mfdim c [gv [gi 1, gi 12], gi 4])),
         ("mf-basis-s12", fn () => expectGen ("mf-basis-s12", gi 1, P.length c [P.mfbasis c [s12]])),
         ("mf-eigenbasis-s12", fn () => expectGen ("mf-eigenbasis-s12", gi 1, P.length c [P.mfeigenbasis c [s12]])),
         ("mf-delta-coefs", fn () => expectParsed ("mf-delta-coefs", "[0, 1, -24, 252, -1472, 4830]",
           P.mfcoefs c [fDelta, gi 5, gi 1])),
         ("mf-ek-4-coefs", fn () => expectParsed ("mf-ek-4-coefs", "[1, 240, 2160, 6720, 17520]",
           P.mfcoefs c [P.mfEk c [gi 4], gi 4, gi 1])),
         ("mf-hecke-t2", fn () => expectParsed ("mf-hecke-t2", "[0, -2, 4, 2, -4]",
           P.mfcoefs c [P.mfhecke c [s11, f11, gi 2], gi 4, gi 1])),
         ("mf-atkin-ev", fn () => expectParsed ("mf-atkin-ev", "[[-1]]", P.mfatkineigenvalues c [s11, gi 11])),
         ("mf-atkin-apply", fn () => expectType ("mf-atkin-apply", "t_VEC", P.mfatkin c [at11, f11])),
         ("mf-cusps-6", fn () => expectParsed ("mf-cusps-6", "[0, 1/2, 1/3, 1/6]", P.mfcusps c [gi 6])),
         ("mf-petersson-delta", fn () => expectRealNear (c, "mf-petersson-delta",
           gp "1.03536205680432092235e-6", P.mfpetersson c [P.mfsymbol c [s12, fDelta]], "1e-14")),
         ("mf-periodpol-delta", fn () => expectGen ("mf-periodpol-delta", gi 11,
           P.length c [P.mfperiodpol c [s12, fDelta]]))]
    end

  fun testModFormHalfAndModSym () =
    let
      val c = PG.withBitPrec (ctx0, 96)
      val sHalf = P.mfinit c [gv [gi 20, gq (5, 2)], gi 1]
      val fHalf = P.component c [P.mfbasis c [sHalf], gi 1]
      val sKohnen = P.mfinit c [gv [gi 4, gq (13, 2)], gi 1]
      val s1_23 = P.mfinit c [gv [gi 23, gi 1, gi ~23], gi 0]
      val f1_23 = P.component c [P.mfeigenbasis c [s1_23], gi 1]
      val sh = P.component c [P.mfshimura c [sHalf, fHalf], gi 1]
      val prm = P.mfparams c [sh]

      val ms11 = P.msinit c [gi 11, gi 2, gi 1]
      val e11 = P.ellinit c [gv [gi 0, gi ~1, gi 1, gi ~10, gi ~20]]
      val fe11 = P.msfromell c [e11, gi 1]
      val ms11Full = P.component c [fe11, gi 1]
      val phi11 = P.component c [fe11, gi 2]
      val msp = P.mspadicinit c [ms11Full, gi 3, gi 4]
      val oms = P.mstooms c [msp, phi11]
      val mom = P.mspadicmoments c [msp, oms]
    in
      runAllChecks
        [("mf-shimura-wt", fn () => expectGen ("mf-shimura-wt", gi 4, P.component c [prm, gi 2])),
         ("mf-kohnenbasis", fn () => expectGen ("mf-kohnenbasis-len", gi 1, P.length c [P.mfkohnenbasis c [sKohnen]])),
         ("mf-galoistype-23", fn () => expectGen ("mf-galoistype-23", gi 6, P.mfgaloistype c [s1_23, f1_23])),
         ("ms-oms", fn () => expectType ("ms-oms", "t_VEC", oms)),
         ("ms-dim-11", fn () => expectGen ("ms-dim-11", gi 2, P.msdim c [ms11])),
         ("ms-hecke-11-2", fn () =>
           let val h2 = P.mshecke c [ms11, gi 2]
           in
             expectParsed ("ms-hecke-11-2-size", "[2, 2]", P.matsize c [h2]);
             expectParsed ("ms-hecke-11-2-charpoly", "x^2 - x - 6", P.charpoly c [h2])
           end),
         ("ms-qexp-11", fn () => expectParsed ("ms-qexp-11", "[1, -2, -1, 2, 1]",
           P.msqexpansion c [ms11, P.msnew c [ms11], gi 5])),
         ("ms-padicL-11-3", fn () =>
           let val pl = P.mspadicL c [mom]
           in
             expectType ("ms-padicL-11-3", "t_PADIC", pl);
             Expect.that ("ms-padicL-11-3-prec",
               case PG.toIntOpt (P.padicprec c [pl, gi 3]) of SOME k => IntInf.>= (k, z 4) | NONE => false);
             Expect.that ("ms-padicL-11-3-val",
               case PG.toIntOpt (P.valuation c [gsub (c, pl, gi 554), gi 3]) of SOME k => IntInf.>= (k, z 4) | NONE => false)
           end)]
    end

  (* ---- 5. Motivic L-Functions & Hypergeometric Motives ---- *)

  fun testLFunZetaAndEll () =
    let
      val c = PG.withBitPrec (ctx0, 96)
      val lz = P.lfuncreate c [gi 1]
      val lzInit = P.lfuninit c [gi 1, gv [gq (1, 2), gi 1, gi 16]]
      val zs = P.lfunzeros c [lzInit, gi 16]
      val e11 = P.ellinit c [gv [gi 0, gi ~1, gi 1, gi ~10, gi ~20]]
      val l11 = P.lfuncreate c [e11]
      val lSym2 = P.lfunsympow c [l11, gi 2]
    in
      runAllChecks
        [("lfun-zeta-2", fn () => expectRealNear (c, "lfun-zeta-2",
           gp "1.64493406684822643647", P.lfun c [lzInit, gi 2], "1e-12")),
         ("lfun-zeta-an", fn () => expectRealVecNear (c, "lfun-zeta-an", [1, 1, 1, 1, 1], P.lfunan c [lz, gi 5], "1e-12")),
         ("lfun-zeta-feq", fn () =>
           Expect.that ("lfun-zeta-feq",
             case P.cmp c [P.lfuncheckfeq c [lzInit], gi ~20] of PG.GInt k => IntInf.<= (k, z 0) | _ => false)),
         ("lfun-zeta-zeros", fn () =>
           (expectGen ("lfun-zeta-zeros-len", gi 1, P.length c [zs]);
            expectRealNear (c, "lfun-zeta-zero1",
              gp "14.134725141734693790", P.component c [zs, gi 1], "1e-10"))),
         ("lfun-conductor-11", fn () => expectGen ("lfun-conductor-11", gi 11,
           P.lfunconductor c [l11, gv [gi 10, gi 15]])),
         ("lfun-sympow-an", fn () => expectRealVecNear (c, "lfun-sympow-an", [1, 2, ~2, 0, ~4, ~4],
           P.lfunan c [lSym2, gi 6], "1e-10"))]
    end

  fun testLFunGenus2MfArtinAndHgm () =
    let
      val c = PG.withBitPrec (ctx0, 96)
      val hG2 = gv [gp "x^5 + x^4", gp "x^3 + x + 1"]
      val lg2 = P.lfungenus2 c [hG2]
      val s12 = P.mfinit c [gv [gi 1, gi 12], gi 0]
      val fDelta = P.mfDelta c []
      val lmf = P.lfunmf c [s12, fDelta]
      val k6 = P.nfinit c [gp "x^6 + 108"]
      val g6 = P.galoisinit c [k6]
      val lArtin = P.lfunartin c [k6, g6, gv [gi 2, gi ~1, gi 0], gi 1]

      val h0 = P.hgminit c [gv [gi 2], gv [gi 1]]
      val lHgm = P.lfunhgm c [h0, gi 2]
    in
      runAllChecks
        [("lfun-genus2-an", fn () => expectRealVecNear (c, "lfun-genus2-an", [1, ~3, ~2, 4, 0], P.lfunan c [lg2, gi 5], "1e-10")),
         ("lfun-mf-an", fn () => expectRealVecNear (c, "lfun-mf-an", [1, ~24, 252, ~1472, 4830], P.lfunan c [lmf, gi 5], "1e-10")),
         ("lfun-artin-1", fn () => expectRealNear (c, "lfun-artin-1",
           gp "0.814624059261141057", P.lfun c [lArtin, gi 1], "1e-10")),
         ("lfun-artin-cond", fn () => expectGen ("lfun-artin-cond", gi 108,
           P.round c [P.component c [P.lfunparams c [lArtin], gi 1]])),
         ("hgm-alpha", fn () => expectParsed ("hgm-alpha", "[[1/2], [0]]", P.hgmalpha c [h0])),
         ("hgm-bydegree-1", fn () => expectLenGe ("hgm-bydegree-1", 1, P.hgmbydegree c [gi 1])),
         ("hgm-coef", fn () => expectGen ("hgm-coef", gi ~1, P.hgmcoef c [h0, gi 2, gi 5])),
         ("hgm-coefs", fn () => expectParsed ("hgm-coefs", "[1, 0, -1, 0, -1]", P.hgmcoefs c [h0, gi 2, gi 5])),
         ("hgm-eulerfactor", fn () => expectParsed ("hgm-eulerfactor", "x + 1", P.hgmeulerfactor c [h0, gi 2, gi 5])),
         ("hgm-lfun-1", fn () => expectRealNear (c, "hgm-lfun-1",
           gp "0.623225240140230513", P.lfun c [lHgm, gi 1], "1e-10"))]
    end

  (* ---- 6. Error Handling (arity, invalid PariGen types, domain errors) ---- *)

  fun testErrors () =
    runAllChecks
      [("err-algadd-arity", fn () => expectMathError ("err-algadd-arity", MathError.Domain, fn () => P.algadd ctx0 [])),
       ("err-algdim-type", fn () => expectMathError ("err-algdim-type", MathError.Domain, fn () => P.algdim ctx0 [gi 5])),
       ("err-nfinit-arity", fn () => expectMathError ("err-nfinit-arity", MathError.Domain, fn () => P.nfinit ctx0 [])),
       ("err-nfdisc-type", fn () => expectMathError ("err-nfdisc-type", MathError.Domain, fn () => P.nfdisc ctx0 [gs "bad"])),
       ("err-nfinit-reducible", fn () => expectAnyMathError ("err-nfinit-reducible", fn () => P.nfinit ctx0 [gp "x^2 - 1"])),
       ("err-ellinit-arity", fn () => expectMathError ("err-ellinit-arity", MathError.Domain, fn () => P.ellinit ctx0 [])),
       ("err-ellap-type", fn () => expectMathError ("err-ellap-type", MathError.Domain, fn () => P.ellap ctx0 [gi 5, gi 2])),
       ("err-ellinit-singular", fn () => expectAnyMathError ("err-ellinit-singular", fn () => P.ellinit ctx0 [gv [gi 0, gi 0, gi 0, gi 0, gi 0]])),
       ("err-mfinit-arity", fn () => expectMathError ("err-mfinit-arity", MathError.Domain, fn () => P.mfinit ctx0 [])),
       ("err-mfdim-type", fn () => expectMathError ("err-mfdim-type", MathError.Domain, fn () => P.mfdim ctx0 [gi 5])),
       ("err-msinit-arity", fn () => expectMathError ("err-msinit-arity", MathError.Domain, fn () => P.msinit ctx0 [])),
       ("err-msdim-type", fn () => expectMathError ("err-msdim-type", MathError.Domain, fn () => P.msdim ctx0 [gi 5])),
       ("err-lfun-arity", fn () => expectMathError ("err-lfun-arity", MathError.Domain, fn () => P.lfun ctx0 [])),
       ("err-lfunan-type", fn () => expectMathError ("err-lfunan-type", MathError.Domain, fn () => P.lfunan ctx0 [gs "bad", gi 5])),
       ("err-hgminit-arity", fn () => expectMathError ("err-hgminit-arity", MathError.Domain, fn () => P.hgminit ctx0 [])),
       ("err-hgmcoef-type", fn () => expectMathError ("err-hgmcoef-type", MathError.Domain, fn () => P.hgmcoef ctx0 [gi 5, gi 2, gi 5]))]

  (* ---- 7. Audit Regression Tests (Wave 14 Slice B) ---- *)

  fun expectPadicCong (c : PG.ctx, label : string, p : int, modExp : int, expected : int, actual : PG.gen) : unit =
    (expectType (label, "t_PADIC", actual);
     Expect.that (label ^ "-prec",
       case PG.toIntOpt (P.padicprec c [actual, gi p]) of
           SOME k => IntInf.>= (k, z modExp)
         | NONE => false);
     Expect.that (label ^ "-cong",
       case PG.toIntOpt (P.valuation c [gsub (c, actual, gi expected), gi p]) of
           SOME k => IntInf.>= (k, z modExp)
         | NONE => false))

  fun testAuditAlgebras () =
    let
      val nfQ = P.nfinit ctx0 [gp "y"]
      val nf2 = P.nfinit ctx0 [gp "y^2 - 2"]
      val csaQ = P.alginit ctx0 [nfQ, gv [gi ~1, gi ~1]]
      val csa2 = P.alginit ctx0 [nf2, gv [gi ~1, gi ~1]]
      val e2 = P.algeltfromnf ctx0 [csa2, gp "y + 2"]
      val csaSplit = P.alginit ctx0 [nfQ, gv [gi ~1, gi 1]]
      (* 1 + j in (-1, 1)_Q satisfies (1 + j)^2 = 2*(1 + j) and nrd(1 + j) = 0 *)
      val sing = P.algquattobasis ctx0 [csaSplit, gv [gi 1, gi 0, gi 1, gi 0]]
      val twoSing = P.algmul ctx0 [csaSplit, sing, sing]
      val csaFromHasse = P.alginit ctx0 [nfQ, gv [gi 2, P.alghassef ctx0 [csaQ], P.alghassei ctx0 [csaQ]]]
      val splitField = P.algsplittingfield ctx0 [csaQ]
    in
      runAllChecks
        [("csa2-norm-abs1", fn () => expectGen ("csa2-norm-abs1", gi 16, P.algnorm ctx0 [csa2, e2, gi 1])),
         ("csa2-trace-abs1", fn () => expectGen ("csa2-trace-abs1", gi 16, P.algtrace ctx0 [csa2, e2, gi 1])),
         ("csa2-charpoly-abs1", fn () => expectParsed ("csa2-charpoly-abs1",
           "z^8 - 16*z^7 + 104*z^6 - 352*z^5 + 664*z^4 - 704*z^3 + 416*z^2 - 128*z + 16",
           P.algcharpoly ctx0 [csa2, e2, gs "z", gi 1])),
         ("csa2-tomatrix-abs1", fn () => expectParsed ("csa2-tomatrix-abs1", "[8, 8]",
           P.matsize ctx0 [P.algtomatrix ctx0 [csa2, e2, gi 1]])),
         ("csa2-poleval-zero", fn () => expectParsed ("csa2-poleval-zero", "[0, 0, 0, 0, 0, 0, 0, 0]~",
           P.algalgtobasis ctx0 [csa2, P.algpoleval ctx0 [csa2, gp "x^2 - 4*x + 2", e2]])),
         ("csa-algrandom-len", fn () => expectGen ("csa-algrandom-len", gi 4,
           P.length ctx0 [P.algrandom ctx0 [csaQ, gi 5]])),
         ("csa-algrandom-neg-err", fn () => expectMathError ("csa-algrandom-neg-err", MathError.Domain,
           fn () => P.algrandom ctx0 [csaQ, gi ~1])),
         ("csa-split-isdivl-yes", fn () => expectGen ("csa-split-isdivl-yes", gi 1,
           P.algisdivl ctx0 [csaSplit, sing, twoSing])),
         ("csa-split-isdivl-no", fn () => expectGen ("csa-split-isdivl-no", gi 0,
           P.algisdivl ctx0 [csaSplit, sing, P.algeltfromnf ctx0 [csaSplit, gi 1]])),
         ("csa-split-divl", fn () =>
           let val q = P.algdivl ctx0 [csaSplit, sing, twoSing]
           in expectGen ("csa-split-divl-check", twoSing, P.algmul ctx0 [csaSplit, sing, q]) end),
         ("csa-split-divr", fn () =>
           let val q = P.algdivr ctx0 [csaSplit, twoSing, sing]
           in expectGen ("csa-split-divr-check", twoSing, P.algmul ctx0 [csaSplit, q, sing]) end),
         ("csa-hassef-roundtrip", fn () => expectGen ("csa-hassef-roundtrip", gi ~64,
           P.algdisc ctx0 [csaFromHasse])),
         ("csa-splittingfield-deg", fn () => expectGen ("csa-splittingfield-deg", gi 2,
           P.poldegree ctx0 [P.m_pol ctx0 splitField])),
         ("csa-newprec-1arg", fn () => expectGen ("csa-newprec-1arg", gi 2,
           P.algdegree ctx0 [P.algnewprec ctx0 [csaQ]])),
         ("csa-newprec-bad", fn () => expectAnyMathError ("csa-newprec-bad",
           fn () => P.algnewprec ctx0 [csaQ, gi 0])),
         ("alggroup-budget-cap", fn () => expectMathError ("alggroup-budget-cap", MathError.Budget,
           fn () => P.alggroup ctx0 [gi 100000]))]
    end

  fun testAuditNfBnrGaloisRnf () =
    let
      val nf2 = P.nfinit ctx0 [gp "y^2 - 2"]
      val nfI = P.nfinit ctx0 [gp "y^2 + 1"]
      val nf23 = P.nfinit ctx0 [gp "y^2 + 23"]
      val pr2 = P.component ctx0 [P.idealprimedec ctx0 [nf23, gi 2], gi 1]
      val id1 = P.idealhnf ctx0 [nf23, pr2]
      val id1Pow4 = P.idealpow ctx0 [nf23, id1, gi 4]
      val bnf5 = P.bnfinit ctx0 [gp "y^2 + 5"]
      val bnr5_3 = P.bnrinit ctx0 [bnf5, gi 3]
      val gal4 = P.galoisinit ctx0 [gp "x^4 + 1"]
    in
      runAllChecks
        [("nfinit-flag3", fn () =>
           let
             val pair = P.nfinit ctx0 [gp "x^3 - 3*x^2 + 3*x - 3", gi 3]
             val nfRed = P.component ctx0 [pair, gi 1]
             val emb = P.component ctx0 [pair, gi 2]
           in
             expectParsed ("nfinit-flag3-pol", "x^3 - 2", P.m_pol ctx0 nfRed);
             expectParsed ("nfinit-flag3-emb", "Mod(x + 1, x^3 - 2)", emb)
           end),
         ("nf-var-preserved-bnf", fn () =>
           expectParsed ("nf-var-preserved-bnf", "y^2 + 5", P.m_pol ctx0 (P.m_nf ctx0 bnf5))),
         ("nfnewprec-1arg", fn () => expectGen ("nfnewprec-1arg", gi ~23,
           P.m_disc ctx0 (P.nfnewprec ctx0 [nf23]))),
         ("nfnewprec-bad", fn () => expectAnyMathError ("nfnewprec-bad",
           fn () => P.nfnewprec ctx0 [nf23, gi ~5])),
         ("modreverse-modulus", fn () => expectParsed ("modreverse-modulus",
           "Mod(1/2*x^2, x^3 - 4)", P.modreverse ctx0 [gp "Mod(x^2, x^3 - 2)"])),
         ("nfhilbert-global-neg", fn () => expectGen ("nfhilbert-global-neg", gi ~1,
           P.nfhilbert ctx0 [nf2, gi ~1, gi ~1])),
         ("nfhilbert-global-pos", fn () => expectGen ("nfhilbert-global-pos", gi 1,
           P.nfhilbert ctx0 [nf2, gi 2, gi ~1])),
         ("nfhilbert-global-mixed", fn () => expectGen ("nfhilbert-global-mixed", gi ~1,
           P.nfhilbert ctx0 [nf2, gp "y", gi ~1])),
         ("nfhilbert-zero-err", fn () => expectMathError ("nfhilbert-zero-err", MathError.Domain,
           fn () => P.nfhilbert ctx0 [nf2, gi 0, gi 1])),
         ("nfeltreduce-frac-ideal", fn () =>
           let
             val halfOk = P.idealinv ctx0 [nfI, P.idealhnf ctx0 [nfI, gi 2]]
             val red = P.nfeltreduce ctx0 [nfI, gc [gq (3, 4), gq (5, 4)], halfOk]
             val diff = P.nfeltadd ctx0 [nfI, gc [gq (3, 4), gq (5, 4)],
               P.nfeltmul ctx0 [nfI, gi ~1, red]]
             val doubled = P.nfeltmul ctx0 [nfI, gi 2, diff]
           in
             expectGen ("nfeltreduce-frac-c1-int", gi 1,
               P.denominator ctx0 [P.component ctx0 [doubled, gi 1]]);
             expectGen ("nfeltreduce-frac-c2-int", gi 1,
               P.denominator ctx0 [P.component ctx0 [doubled, gi 2]])
           end),
         ("conjvec-cubic-len3", fn () => expectGen ("conjvec-cubic-len3", gi 3,
           P.length ctx0 [P.conjvec ctx0 [gp "Mod(x, x^3 - 2)"]])),
         ("conjvec-quad5", fn () => expectGen ("conjvec-quad5-len", gi 2,
           P.length ctx0 [P.conjvec ctx0 [P.quadgen ctx0 [gi 5]]])),
         ("nfisincl-flag1", fn () =>
           let val inc = P.nfisincl ctx0 [gp "x^2 - 2", gp "x^4 - 2", gi 1]
           in
             expectType ("nfisincl-flag1-type", "t_POL", inc);
             expectGen ("nfisincl-flag1-deg", gi 2, P.poldegree ctx0 [inc])
           end),
         ("idealred-factor-direction", fn () =>
           let
             val pair = P.idealred ctx0 [nf23, gv [id1Pow4, gi 1]]
             val jRed = P.component ctx0 [pair, gi 1]
             val beta = P.component ctx0 [pair, gi 2]
             val expected = P.idealdiv ctx0 [nf23, id1Pow4, P.idealhnf ctx0 [nf23, beta]]
           in
             expectGen ("idealred-J-div-beta", expected, jRed)
           end),
         ("idealstar-flag0", fn () =>
           let val st = P.idealstar ctx0 [nfI, gi 5, gi 0]
           in
             expectGen ("idealstar-flag0-ord", gi 16, P.component ctx0 [st, gi 1]);
             expectParsed ("idealstar-flag0-cyc", "[4, 4]", P.component ctx0 [st, gi 2])
           end),
         ("bnrconductor-bnf-mod", fn () => expectType ("bnrconductor-bnf-mod", "t_VEC",
           P.bnrconductor ctx0 [bnf5, gi 3])),
         ("bnrdisc-bnf-mod", fn () => expectParsed ("bnrdisc-bnf-mod", "[8, 0, 12960000]",
           P.bnrdisc ctx0 [bnf5, gi 3])),
         ("bnrdisc-rel", fn () => expectParsed ("bnrdisc-rel", "[4, 0, [9, 0; 0, 9]]",
           P.bnrdisc ctx0 [bnr5_3, gv [], gi 1])),
         ("galoisisabelian-flags", fn () =>
           (expectParsed ("gal-ab-0", "[2, 0; 0, 2]", P.galoisisabelian ctx0 [gal4, gi 0]);
            expectGen ("gal-ab-1", gi 1, P.galoisisabelian ctx0 [gal4, gi 1]);
            expectParsed ("gal-ab-2", "[2, 2]", P.galoisisabelian ctx0 [gal4, gi 2]))),
         ("galoissubcyclo-int", fn () => expectParsed ("galoissubcyclo-int", "x^2 + x + 2",
           P.galoissubcyclo ctx0 [gi 7, gi 2])),
         ("galoissubcyclo-vec", fn () => expectParsed ("galoissubcyclo-vec", "x^2 + x - 1",
           P.galoissubcyclo ctx0 [gi 15, gv [gi 4, gi 11]])),
         ("rnfdedekind-flag1", fn () =>
           let val prI2 = P.component ctx0 [P.idealprimedec ctx0 [nfI, gi 2], gi 1]
           in expectGen ("rnfdedekind-flag1", gi 0, P.rnfdedekind ctx0 [nfI, gp "x^2 - 2", prI2, gi 1]) end),
         ("rnfconductor-3tuple", fn () =>
           let val rc = P.rnfconductor ctx0 [bnf5, gp "x^2 + 1"]
           in
             expectGen ("rnfconductor-len", gi 3, P.length ctx0 [rc]);
             expectGen ("rnfconductor-bnr-no", gi 2, P.m_no ctx0 (P.component ctx0 [rc, gi 2]))
           end),
         ("rnfnormgroup-2arg", fn () => expectType ("rnfnormgroup-2arg", "t_MAT",
           P.rnfnormgroup ctx0 [P.bnrinit ctx0 [bnf5, gi 1], gp "x^2 + 1"])),
         ("ragged-mat-rejected", fn () => expectMathError ("ragged-mat-rejected", MathError.Domain,
           fn () => P.idealhnf ctx0 [nfI, gm [[gi 1, gi 0], [gi 0]]]))]
    end

  fun testAuditEllHyperellAndPadic () =
    let
      val c = PG.withBitPrec (ctx0, 128)
      val e11 = P.ellinit c [gv [gi 0, gi ~1, gi 1, gi ~10, gi ~20]]
      val e14 = P.ellinit c [gv [gi 1, gi 0, gi 1, gi 4, gi ~6]]
      val eF13 = P.ellinit c [gv [gi 0, gi 0, gi 0, gi 1, gi 1], gi 13]
      val e11p11 = P.ellinit c [e11, gp "O(11^5)"]
      val e14p2 = P.ellinit c [e14, gp "O(2^6)"]
      val hG2F2 = gv [gp "Mod(1, 2)*(x^5 + x^4)", gp "Mod(1, 2)*(x^3 + x + 1)"]
      val bsd11_5_8 = P.ellpadicbsd c [e11, gi 5, gi 5, gi 8]
    in
      runAllChecks
        [("ellinit-prime-dom-F13", fn () => expectGen ("ellinit-prime-dom-F13-card", gi 18,
           P.ellcard c [eF13])),
         ("ellinit-bad-dom-int", fn () => expectMathError ("ellinit-bad-dom-int", MathError.Domain,
           fn () => P.ellinit c [gv [gi 0, gi 0, gi 0, gi 1, gi 1], gi 4])),
         ("ellordinate-F13", fn () =>
           let val ys = P.ellordinate c [eF13, gi 0]
           in
             expectGen ("ellordinate-F13-len", gi 2, P.length c [ys]);
             expectGen ("ellordinate-F13-on1", gi 1,
               P.ellisoncurve c [eF13, gv [gi 0, P.component c [ys, gi 1]]])
           end),
         ("ellgroup-F13-flag1", fn () =>
           let val grp = P.ellgroup c [e11, gi 13, gi 1]
           in
             expectGen ("ellgroup-F13-ord", gi 10, P.component c [grp, gi 1]);
             expectParsed ("ellgroup-F13-cyc", "[10]", P.component c [grp, gi 2]);
             expectGen ("ellgroup-F13-gens", gi 1, P.length c [P.component c [grp, gi 3]])
           end),
         ("ellrootno-inf-0", fn () => expectGen ("ellrootno-inf-0", gi ~1,
           P.ellrootno c [e11, gi 0])),
         ("ellsigma-log-flag1", fn () => expectRealNear (c, "ellsigma-log-flag1",
           gp "-2.302602425745950974215", P.ellsigma c [e11, gp "0.1", gi 1], "1e-12")),
         ("elllseries-2arg", fn () => expectRealNear (c, "elllseries-2arg",
           gp "0.54604803621501351833", P.elllseries c [e11, gi 2], "1e-12")),
         ("ellfromj-padic-zero", fn () =>
           let val e0 = P.ellfromj c [gp "O(5^4)"]
           in
             expectPadicCong (c, "ellfromj-padic-zero-j", 5, 4, 0, P.m_j c e0);
             expectPadicCong (c, "ellfromj-padic-zero-a3", 5, 4, 1, P.m_a3 c e0);
             expectPadicCong (c, "ellfromj-padic-zero-disc", 5, 4, ~27, P.m_disc c e0)
           end),
         ("ellfromj-intmod", fn () => expectType ("ellfromj-intmod", "t_FFELT",
           P.m_j c (P.ellfromj c [gp "Mod(3, 13)"]))),
         ("m-tate-11-p11", fn () => expectType ("m-tate-11-p11-u", "t_PADIC",
           P.component c [P.m_tate c e11p11, gi 2])),
         ("m-tate-14-p2-nonsq", fn () => expectType ("m-tate-14-p2-u", "t_POLMOD",
           P.component c [P.m_tate c e14p2, gi 2])),
         ("m-tate-good-err", fn () => expectMathError ("m-tate-good-err", MathError.Domain,
           fn () => P.m_tate c (P.ellinit c [e11, gp "O(5^5)"]))),
         ("hyperell-charpoly-f2", fn () => expectParsed ("hyperell-charpoly-f2",
           "x^4 + 3*x^3 + 5*x^2 + 6*x + 4", P.hyperellcharpoly c [hG2F2])),
         (* Wave 13 exact p-adic BSD & Teichmuller-twisted ellpadicL regressions *)
         ("ellpadicbsd-11a1-p5-D8-rank", fn () => expectGen ("ellpadicbsd-11a1-p5-D8-rank",
           gi 1, P.component c [bsd11_5_8, gi 1])),
         ("ellpadicbsd-11a1-p5-D8-lead", fn () => expectPadicCong (c,
           "ellpadicbsd-11a1-p5-D8-lead", 5, 5, 350, P.component c [bsd11_5_8, gi 2])),
         ("ellpadicbsd-D0-err", fn () => expectMathError ("ellpadicbsd-D0-err", MathError.Domain,
           fn () => P.ellpadicbsd c [e11, gi 3, gi 4, gi 0])),
         ("ellpadicL-11-p5-s0-r0", fn () => expectPadicCong (c,
           "ellpadicL-11-p5-s0-r0", 5, 5, 605, P.ellpadicL c [e11, gi 5, gi 5, gi 0, gi 0])),
         ("ellpadicL-11-p5-s1-r0", fn () => expectPadicCong (c,
           "ellpadicL-11-p5-s1-r0", 5, 5, 512, P.ellpadicL c [e11, gi 5, gi 5, gi 1, gi 0])),
         ("ellpadicL-11-p5-s2-r0", fn () => expectPadicCong (c,
           "ellpadicL-11-p5-s2-r0", 5, 5, 2980, P.ellpadicL c [e11, gi 5, gi 5, gi 2, gi 0])),
         ("ellpadicL-11-p3-s0-r1", fn () => expectPadicCong (c,
           "ellpadicL-11-p3-s0-r1", 3, 3, 3, P.ellpadicL c [e11, gi 3, gi 4, gi 0, gi 1])),
         ("ellpadicL-11-p5-s0-r1-D8", fn () => expectPadicCong (c,
           "ellpadicL-11-p5-s0-r1-D8", 5, 3, 50, P.ellpadicL c [e11, gi 5, gi 4, gi 0, gi 1, gi 8])),
         ("ellpadicL-D0-err", fn () => expectMathError ("ellpadicL-D0-err", MathError.Domain,
           fn () => P.ellpadicL c [e11, gi 5, gi 4, gi 0, gi 0, gi 0]))]
    end

  fun testAuditModFormModSymLFun () =
    let
      val c = PG.withBitPrec (ctx0, 96)
      val s12 = P.mfinit c [gv [gi 1, gi 12], gi 0]
      val fDelta = P.mfDelta c []
      val fE12 = P.mfEk c [gi 12]
      val ms11 = P.msinit c [gi 11, gi 2, gi 1]
      val ms11New = P.msnew c [ms11]
      val zetaClosure = PG.GClosure (fn (_, xs) =>
        case xs of
            [PG.GInt n] => PG.GVec (Vector.tabulate (IntInf.toInt n, fn _ => gi 1))
          | _ => gv [])
      val lZetaReal1 = P.lfuncreate c [gv [zetaClosure, gi 1, gv [gi 0], gi 1, gi 1, gi 1, gi 1]]
      val lZeta1Box = P.lfuninit c [gi 1, gv [gi 16]]
    in
      runAllChecks
        [("mfdim-handle", fn () => expectGen ("mfdim-handle", gi 1, P.mfdim c [s12])),
         ("mfsturm-handle", fn () => expectGen ("mfsturm-handle", gi 1, P.mfsturm c [s12])),
         ("mfspace-handle", fn () => expectGen ("mfspace-handle", gi 0, P.mfspace c [s12])),
         ("mfspace-member", fn () => expectGen ("mfspace-member", gi 0, P.mfspace c [s12, fDelta])),
         ("mfspace-nonmember", fn () => expectGen ("mfspace-nonmember", gi ~1, P.mfspace c [s12, fE12])),
         ("mfTheta-m3", fn () => expectParsed ("mfTheta-m3", "[0, 2, 0, 0, -4, 0, 0, 0, 0, 0, 0]",
           P.mfcoefs c [P.mfTheta c [gi ~3], gi 10, gi 1])),
         ("mfTheta-5", fn () => expectParsed ("mfTheta-5", "[0, 2, 0, 0, -2, 0, 0, 0, 0, -2, 0]",
           P.mfcoefs c [P.mfTheta c [gi 5], gi 10, gi 1])),
         ("mfeisenstein-1arg", fn () => expectParsed ("mfeisenstein-1arg", "[1/240, 1, 9, 28, 73, 126, 252]",
           P.mfcoefs c [P.mfeisenstein c [gi 4], gi 6, gi 1])),
         ("mfeisenstein-3-m3-1", fn () => expectParsed ("mfeisenstein-3-m3-1", "[-1/9, 1, -3, 1, 13, -24, -3]",
           P.mfcoefs c [P.mfeisenstein c [gi 3, gi ~3, gi 1], gi 6, gi 1])),
         ("msdim-subspace", fn () => expectGen ("msdim-subspace", gi 1, P.msdim c [ms11New])),
         ("mslattice-1arg", fn () => expectParsed ("mslattice-1arg", "[2, 2]",
           P.matsize c [P.mslattice c [ms11]])),
         ("msqexp-noneig-err", fn () =>
           let
             val cands = [gv [gi 1, gi 0], gv [gi 0, gi 1], gv [gi 1, gi 1], gv [gi 1, gi 2], gv [gi 1, gi 3]]
             fun raisesDomain v =
               ((let val _ = P.msqexpansion c [ms11, v, gi 5] in false end)
                handle MathError.Error {kind = MathError.Domain, ...} => true)
           in
             Expect.that ("msqexp-noneig-err", List.exists raisesDomain cands)
           end),
         ("lfun-disc-2", fn () => expectGen ("lfun-disc-2-cond", gi 8,
           P.round c [P.component c [P.lfunparams c [P.lfuncreate c [gi 2]], gi 1]])),
         ("lfun-disc-m1", fn () => expectGen ("lfun-disc-m1-cond", gi 4,
           P.round c [P.component c [P.lfunparams c [P.lfuncreate c [gi ~1]], gi 1]])),
         ("lfun-disc-0-err", fn () => expectMathError ("lfun-disc-0-err", MathError.Domain,
           fn () => P.lfuncreate c [gi 0])),
         ("lfuntwist-1-m3", fn () => expectGen ("lfuntwist-1-m3-cond", gi 3,
           P.round c [P.component c [P.lfunparams c [P.lfuntwist c [gi 1, gi ~3]], gi 1]])),
         ("lfuntwist-1-2", fn () => expectGen ("lfuntwist-1-2-cond", gi 8,
           P.round c [P.component c [P.lfunparams c [P.lfuntwist c [gi 1, gi 2]], gi 1]])),
         ("lfuncreate-real1", fn () => expectRealNear (c, "lfuncreate-real1",
           gp "1.64493406684822643647", P.lfun c [lZetaReal1, gi 2], "1e-10")),
         ("lfuninit-1elem-box", fn () => expectRealNear (c, "lfuninit-1elem-box",
           gp "1.64493406684822643647", P.lfun c [lZeta1Box, gi 2], "1e-12")),
         ("lfunmf-1arg-space", fn () => expectGen ("lfunmf-1arg-space-len", gi 1,
           P.length c [P.lfunmf c [s12]])),
         ("lfuneuler-nonprime-err", fn () => expectMathError ("lfuneuler-nonprime-err", MathError.NotPrime,
           fn () => P.lfuneuler c [gi 1, gi 4])),
         ("lfuneuler-budget-err", fn () => expectMathError ("lfuneuler-budget-err", MathError.Budget,
           fn () => P.lfuneuler c [gi 1, gi 100003])),
         ("hgmbydegree-0", fn () => expectGen ("hgmbydegree-0", gi 0,
           P.length c [P.hgmbydegree c [gi 0]])),
         ("hgmbydegree-neg-err", fn () => expectMathError ("hgmbydegree-neg-err", MathError.Domain,
           fn () => P.hgmbydegree c [gi ~1])),
         ("hgmbydegree-budget-err", fn () => expectMathError ("hgmbydegree-budget-err", MathError.Budget,
           fn () => P.hgmbydegree c [gi 50]))]
    end

  val tests =
    Test.describe "compat/pari/pari_upper"
      [Test.it "algebras" testAlgebras,
       Test.it "nf-and-ideals" testNfAndIdeals,
       Test.it "bnf-and-bnr" testBnfAndBnr,
       Test.it "rnf" testRnf,
       Test.it "galois-and-gchar" testGaloisAndGChar,
       Test.it "ell-11a1" testEll11a1,
       Test.it "ell-37a1-and-hyperell" testEll37a1AndHyperell,
       Test.it "modform-core" testModFormCore,
       Test.it "modform-half-and-modsym" testModFormHalfAndModSym,
       Test.it "lfun-zeta-and-ell" testLFunZetaAndEll,
       Test.it "lfun-genus2-mf-artin-hgm" testLFunGenus2MfArtinAndHgm,
       Test.it "error-handling" testErrors,
       Test.it "audit-algebras" testAuditAlgebras,
       Test.it "audit-nf-bnr-galois-rnf" testAuditNfBnrGaloisRnf,
       Test.it "audit-ell-hyperell-padic" testAuditEllHyperellAndPadic,
       Test.it "audit-modform-modsym-lfun" testAuditModFormModSymLFun]
end

structure PariUpperTestMain =
  Main (struct val name = "compat/pari/pari_upper" val tests = PariUpperTest.tests end)
val () = PariUpperTestMain.main ()
