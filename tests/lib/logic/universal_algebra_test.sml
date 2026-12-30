(* libraries: test/unit unicode digest logic *)
(* Milestone M4 unit test suite: UniversalAlgebra (docs/plans/lib/logic.md, M4). *)
structure LogicUniversalAlgebraTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  (* ---- Shared Algebra Signature Builders ---- *)

  fun makeGroupSig (withProps : bool) =
    let
      val (s, gSort) = Signature.addSort (Signature.empty, "G")
      val (s, eSym) = Signature.addSymbol (s, {
        name = "e", argSorts = [], resultSort = gSort, props = [], syntax = NONE
      })
      val (s, invSym) = Signature.addSymbol (s, {
        name = "inv", argSorts = [gSort], resultSort = gSort, props = [], syntax = NONE
      })
      val mulProps =
        if withProps then [Signature.Associative, Signature.Identity eSym]
        else []
      val (s, mulSym) = Signature.addSymbol (s, {
        name = "mul", argSorts = [gSort, gSort], resultSort = gSort, props = mulProps, syntax = NONE
      })
    in
      {sign = s, sort = gSort, e = eSym, inv = invSym, mul = mulSym}
    end

  fun makeRingSig () =
    let
      val (s, rSort) = Signature.addSort (Signature.empty, "R")
      val (s, zero) = Signature.addSymbol (s, {
        name = "0", argSorts = [], resultSort = rSort, props = [], syntax = NONE
      })
      val (s, one) = Signature.addSymbol (s, {
        name = "1", argSorts = [], resultSort = rSort, props = [], syntax = NONE
      })
      val (s, neg) = Signature.addSymbol (s, {
        name = "neg", argSorts = [rSort], resultSort = rSort, props = [], syntax = NONE
      })
      val (s, add) = Signature.addSymbol (s, {
        name = "add", argSorts = [rSort, rSort], resultSort = rSort, props = [], syntax = NONE
      })
      val (s, mul) = Signature.addSymbol (s, {
        name = "mul", argSorts = [rSort, rSort], resultSort = rSort, props = [], syntax = NONE
      })
    in
      {sign = s, sort = rSort, zero = zero, one = one, neg = neg, add = add, mul = mul}
    end

  fun makeHeytingSig () =
    let
      val (s, hSort) = Signature.addSort (Signature.empty, "H")
      val (s, bot) = Signature.addSymbol (s, {
        name = "bot", argSorts = [], resultSort = hSort, props = [], syntax = NONE
      })
      val (s, top) = Signature.addSymbol (s, {
        name = "top", argSorts = [], resultSort = hSort, props = [], syntax = NONE
      })
      val (s, meet) = Signature.addSymbol (s, {
        name = "meet", argSorts = [hSort, hSort], resultSort = hSort, props = [], syntax = NONE
      })
      val (s, join) = Signature.addSymbol (s, {
        name = "join", argSorts = [hSort, hSort], resultSort = hSort, props = [], syntax = NONE
      })
      val (s, impl) = Signature.addSymbol (s, {
        name = "impl", argSorts = [hSort, hSort], resultSort = hSort, props = [], syntax = NONE
      })
      val (s, neg) = Signature.addSymbol (s, {
        name = "neg", argSorts = [hSort], resultSort = hSort, props = [], syntax = NONE
      })
    in
      {sign = s, sort = hSort, bot = bot, top = top, meet = meet, join = join, impl = impl, neg = neg}
    end

  (* ---- 1. Finite Sigma-Algebras: V4, S3, Z/4Z, B2, H3 & Many-Sorted ---- *)

  fun testFiniteAlgebrasGroups () =
    let
      val g = makeGroupSig false
      val x = Term.Var (Term.mkVar ("x", #sort g))
      val y = Term.Var (Term.mkVar ("y", #sort g))
      val z = Term.Var (Term.mkVar ("z", #sort g))
      val te = Term.mkConst (#e g)
      fun mul (a, b) = Term.App (#mul g, [a, b])
      fun inv a = Term.App (#inv g, [a])

      val eqLeftId = (mul (te, x), x)
      val eqRightId = (mul (x, te), x)
      val eqLeftInv = (mul (inv x, x), te)
      val eqRightInv = (mul (x, inv x), te)
      val eqAssoc = (mul (mul (x, y), z), mul (x, mul (y, z)))
      val eqComm = (mul (x, y), mul (y, x))
      val eqInvol = (mul (x, x), te)
      val eqInvAnti = (inv (mul (x, y)), mul (inv y, inv x))

      (* Klein Four-Group V4: XOR on {0, 1, 2, 3} *)
      fun xor4 (a, b) =
        let
          val hiA = a div 2
          val loA = a mod 2
          val hiB = b div 2
          val loB = b mod 2
          val hi = if hiA = hiB then 0 else 1
          val lo = if loA = loB then 0 else 1
        in
          hi * 2 + lo
        end

      val v4 = UniversalAlgebra.makeFiniteAlgebra {
        name = "V4",
        sign = #sign g,
        carriers = [(#sort g, Vector.fromList ["e", "a", "b", "c"])],
        operations = [
          (#e g, fn [] => 0 | _ => ~1),
          (#inv g, fn [a] => a | _ => ~1),
          (#mul g, fn [a, b] => xor4 (a, b) | _ => ~1)
        ]
      }

      val () = check ("V4 name", UniversalAlgebra.algebraName v4 = "V4")
      val () = check ("V4 carrierSize", UniversalAlgebra.carrierSize (v4, #sort g) = 4)
      val () = check ("V4 elementName 0", UniversalAlgebra.elementName (v4, #sort g, 0) = "e")
      val () = check ("V4 elementName 3", UniversalAlgebra.elementName (v4, #sort g, 3) = "c")
      val () = check ("V4 left_id", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqLeftId))))
      val () = check ("V4 right_id", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqRightId))))
      val () = check ("V4 left_inv", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqLeftInv))))
      val () = check ("V4 right_inv", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqRightInv))))
      val () = check ("V4 assoc", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqAssoc))))
      val () = check ("V4 commutative", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqComm))))
      val () = check ("V4 x*x=e", not (Option.isSome (UniversalAlgebra.checkEquationFinite (v4, eqInvol))))
      val () =
        (case UniversalAlgebra.checkEquationFinite (v4, (x, te)) of
           SOME ce =>
             check ("V4 x=e first counterexample is x=1",
                    #lhsValue ce = 1 andalso #rhsValue ce = 0
                    andalso #assignment ce = [(Term.mkVar ("x", #sort g), 1)])
         | NONE => check ("V4 x=e must fail", false))

      (* Symmetric Group S3:
         0 = id, 1 = (123), 2 = (132), 3 = (12), 4 = (13), 5 = (23)
         Multiplication f * g = f o g (apply g then f). *)
      val s3MulTbl = Vector.fromList [
        0, 1, 2, 3, 4, 5,
        1, 2, 0, 4, 5, 3,
        2, 0, 1, 5, 3, 4,
        3, 5, 4, 0, 2, 1,
        4, 3, 5, 1, 0, 2,
        5, 4, 3, 2, 1, 0
      ]
      val s3InvTbl = Vector.fromList [0, 2, 1, 3, 4, 5]

      val s3 = UniversalAlgebra.makeFiniteAlgebra {
        name = "S3",
        sign = #sign g,
        carriers = [(#sort g, Vector.fromList ["id", "(123)", "(132)", "(12)", "(13)", "(23)"])],
        operations = [
          (#e g, fn [] => 0 | _ => ~1),
          (#inv g, fn [a] => Vector.sub (s3InvTbl, a) | _ => ~1),
          (#mul g, fn [a, b] => Vector.sub (s3MulTbl, a * 6 + b) | _ => ~1)
        ]
      }

      val () = check ("S3 carrierSize = 6", UniversalAlgebra.carrierSize (s3, #sort g) = 6)
      val () = check ("S3 left_id", not (Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqLeftId))))
      val () = check ("S3 right_id", not (Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqRightId))))
      val () = check ("S3 left_inv", not (Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqLeftInv))))
      val () = check ("S3 right_inv", not (Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqRightInv))))
      val () = check ("S3 assoc", not (Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqAssoc))))
      val () = check ("S3 inv(x*y)=inv(y)*inv(x)",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqInvAnti))))
      val () =
        (case UniversalAlgebra.checkEquationFinite (s3, eqComm) of
           SOME ce =>
             let
               val lv = UniversalAlgebra.evalTerm (s3, #assignment ce, #1 eqComm)
               val rv = UniversalAlgebra.evalTerm (s3, #assignment ce, #2 eqComm)
             in
               check ("S3 refutes commutativity",
                      lv = #lhsValue ce andalso rv = #rhsValue ce andalso lv <> rv)
             end
         | NONE => check ("S3 must refute commutativity", false))
      val () =
        check ("S3 refutes x*x=e",
               Option.isSome (UniversalAlgebra.checkEquationFinite (s3, eqInvol)))
    in
      ()
    end

  fun testFiniteAlgebrasRingBoolHeyting () =
    let
      (* Z / 4Z commutative ring *)
      val r = makeRingSig ()
      val rx = Term.Var (Term.mkVar ("x", #sort r))
      val ry = Term.Var (Term.mkVar ("y", #sort r))
      val rz = Term.Var (Term.mkVar ("z", #sort r))
      val r0 = Term.mkConst (#zero r)
      val r1 = Term.mkConst (#one r)
      fun rAdd (a, b) = Term.App (#add r, [a, b])
      fun rMul (a, b) = Term.App (#mul r, [a, b])
      fun rNeg a = Term.App (#neg r, [a])

      val z4 = UniversalAlgebra.makeFiniteAlgebra {
        name = "Z/4Z",
        sign = #sign r,
        carriers = [(#sort r, Vector.fromList ["0", "1", "2", "3"])],
        operations = [
          (#zero r, fn [] => 0 | _ => ~1),
          (#one r, fn [] => 1 | _ => ~1),
          (#neg r, fn [a] => (4 - a) mod 4 | _ => ~1),
          (#add r, fn [a, b] => (a + b) mod 4 | _ => ~1),
          (#mul r, fn [a, b] => (a * b) mod 4 | _ => ~1)
        ]
      }

      val () = check ("Z/4Z add assoc",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite
                                            (z4, (rAdd (rAdd (rx, ry), rz), rAdd (rx, rAdd (ry, rz)))))))
      val () = check ("Z/4Z add comm",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (z4, (rAdd (rx, ry), rAdd (ry, rx))))))
      val () = check ("Z/4Z add inv",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (z4, (rAdd (rx, rNeg rx), r0)))))
      val () = check ("Z/4Z mul id",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (z4, (rMul (rx, r1), rx)))))
      val () = check ("Z/4Z left distrib",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite
                                            (z4, (rMul (rx, rAdd (ry, rz)), rAdd (rMul (rx, ry), rMul (rx, rz)))))))
      val () = check ("Z/4Z refutes x+x=0",
                      Option.isSome (UniversalAlgebra.checkEquationFinite (z4, (rAdd (rx, rx), r0))))
      val () = check ("Z/4Z refutes x*x=x (not Boolean ring)",
                      Option.isSome (UniversalAlgebra.checkEquationFinite (z4, (rMul (rx, rx), rx))))

      (* Boolean algebra B2 and 3-element Heyting chain H3 *)
      val h = makeHeytingSig ()
      val hx = Term.Var (Term.mkVar ("x", #sort h))
      val hy = Term.Var (Term.mkVar ("y", #sort h))
      val hz = Term.Var (Term.mkVar ("z", #sort h))
      val hBot = Term.mkConst (#bot h)
      val hTop = Term.mkConst (#top h)
      fun hMeet (a, b) = Term.App (#meet h, [a, b])
      fun hJoin (a, b) = Term.App (#join h, [a, b])
      fun hImpl (a, b) = Term.App (#impl h, [a, b])
      fun hNeg a = Term.App (#neg h, [a])

      val b2 = UniversalAlgebra.makeFiniteAlgebra {
        name = "B2",
        sign = #sign h,
        carriers = [(#sort h, Vector.fromList ["0", "1"])],
        operations = [
          (#bot h, fn [] => 0 | _ => ~1),
          (#top h, fn [] => 1 | _ => ~1),
          (#meet h, fn [a, b] => if a < b then a else b | _ => ~1),
          (#join h, fn [a, b] => if a > b then a else b | _ => ~1),
          (#impl h, fn [a, b] => if a <= b then 1 else b | _ => ~1),
          (#neg h, fn [a] => if a = 0 then 1 else 0 | _ => ~1)
        ]
      }

      val h3 = UniversalAlgebra.makeFiniteAlgebra {
        name = "H3",
        sign = #sign h,
        carriers = [(#sort h, Vector.fromList ["0", "1/2", "1"])],
        operations = [
          (#bot h, fn [] => 0 | _ => ~1),
          (#top h, fn [] => 2 | _ => ~1),
          (#meet h, fn [a, b] => if a < b then a else b | _ => ~1),
          (#join h, fn [a, b] => if a > b then a else b | _ => ~1),
          (#impl h, fn [a, b] => if a <= b then 2 else b | _ => ~1),
          (#neg h, fn [a] => if a = 0 then 2 else 0 | _ => ~1)
        ]
      }

      val eqLem = (hJoin (hx, hNeg hx), hTop)
      val eqDne = (hNeg (hNeg hx), hx)
      val eqTripleNeg = (hNeg (hNeg (hNeg hx)), hNeg hx)
      val eqPeirce = (hImpl (hImpl (hImpl (hx, hy), hx), hx), hTop)
      val eqHeyt1 = (hMeet (hx, hImpl (hx, hy)), hMeet (hx, hy))
      val eqHeyt2 = (hImpl (hx, hMeet (hy, hz)), hMeet (hImpl (hx, hy), hImpl (hx, hz)))
      val eqBot = (hNeg hTop, hBot)

      val () = check ("B2 LEM holds", not (Option.isSome (UniversalAlgebra.checkEquationFinite (b2, eqLem))))
      val () = check ("B2 DNE holds", not (Option.isSome (UniversalAlgebra.checkEquationFinite (b2, eqDne))))
      val () = check ("B2 Peirce holds", not (Option.isSome (UniversalAlgebra.checkEquationFinite (b2, eqPeirce))))
      val () = check ("B2 neg(top)=bot", not (Option.isSome (UniversalAlgebra.checkEquationFinite (b2, eqBot))))

      val () = check ("H3 triple negation holds",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (h3, eqTripleNeg))))
      val () = check ("H3 Heyting axiom 1 holds",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (h3, eqHeyt1))))
      val () = check ("H3 Heyting axiom 2 holds",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (h3, eqHeyt2))))
      val () =
        (case UniversalAlgebra.checkEquationFinite (h3, eqLem) of
           SOME ce =>
             check ("H3 refutes LEM at 1/2",
                    #lhsValue ce = 1 andalso #rhsValue ce = 2
                    andalso UniversalAlgebra.elementName (h3, #sort h, #lhsValue ce) = "1/2")
         | NONE => check ("H3 must refute LEM", false))
      val () =
        (case UniversalAlgebra.checkEquationFinite (h3, eqDne) of
           SOME ce =>
             check ("H3 refutes DNE at 1/2",
                    #lhsValue ce = 2 andalso #rhsValue ce = 1)
         | NONE => check ("H3 must refute DNE", false))
      val () =
        (case UniversalAlgebra.checkEquationFinite (h3, eqPeirce) of
           SOME ce =>
             check ("H3 refutes Peirce's law",
                    #lhsValue ce <> #rhsValue ce andalso #rhsValue ce = 2)
         | NONE => check ("H3 must refute Peirce's law", false))
    in
      ()
    end

  fun testFiniteAlgebraManySortedAndGuards () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "I")
      val (s, bSort) = Signature.addSort (s, "B")
      val (s, eqSym) = Signature.addSymbol (s, {
        name = "eq", argSorts = [iSort, iSort], resultSort = bSort, props = [], syntax = NONE
      })
      val (s, iteSym) = Signature.addSymbol (s, {
        name = "ite", argSorts = [bSort, iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, notSym) = Signature.addSymbol (s, {
        name = "not", argSorts = [bSort], resultSort = bSort, props = [], syntax = NONE
      })

      val msAlg = UniversalAlgebra.makeFiniteAlgebra {
        name = "MultiSorted",
        sign = s,
        carriers = [
          (iSort, Vector.fromList ["0", "1", "2"]),
          (bSort, Vector.fromList ["false", "true"])
        ],
        operations = [
          (eqSym, fn [a, b] => if a = b then 1 else 0 | _ => ~1),
          (iteSym, fn [c, t, f] => if c = 1 then t else f | _ => ~1),
          (notSym, fn [c] => if c = 0 then 1 else 0 | _ => ~1)
        ]
      }

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val vb = Term.mkVar ("b", bSort)

      val eqValid =
        (Term.App (iteSym, [Term.App (eqSym, [Term.Var vx, Term.Var vx]), Term.Var vy, Term.Var vz]),
         Term.Var vy)
      val eqInvalid =
        (Term.App (iteSym, [Term.App (notSym, [Term.Var vb]), Term.Var vx, Term.Var vy]),
         Term.App (iteSym, [Term.Var vb, Term.Var vx, Term.Var vy]))

      val () = check ("many-sorted valid equation",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (msAlg, eqValid))))
      val () =
        (case UniversalAlgebra.checkEquationFinite (msAlg, eqInvalid) of
           SOME ce =>
             check ("many-sorted counterexample verified",
                    UniversalAlgebra.evalTerm (msAlg, #assignment ce, #1 eqInvalid) = #lhsValue ce
                    andalso UniversalAlgebra.evalTerm (msAlg, #assignment ce, #2 eqInvalid) = #rhsValue ce
                    andalso #lhsValue ce <> #rhsValue ce)
         | NONE => check ("many-sorted invalid equation must fail", false))

      (* Ground equation check *)
      val (sG, aSort) = Signature.addSort (Signature.empty, "A")
      val (sG, c0) = Signature.addSymbol (sG, {
        name = "c0", argSorts = [], resultSort = aSort, props = [], syntax = NONE
      })
      val (sG, c1) = Signature.addSymbol (sG, {
        name = "c1", argSorts = [], resultSort = aSort, props = [], syntax = NONE
      })
      val gAlg = UniversalAlgebra.makeFiniteAlgebra {
        name = "GroundAlg",
        sign = sG,
        carriers = [(aSort, Vector.fromList ["zero", "one"])],
        operations = [(c0, fn [] => 0 | _ => ~1), (c1, fn [] => 1 | _ => ~1)]
      }
      val () = check ("ground valid eq",
                      not (Option.isSome (UniversalAlgebra.checkEquationFinite (gAlg, (Term.mkConst c0, Term.mkConst c0)))))
      val () =
        (case UniversalAlgebra.checkEquationFinite (gAlg, (Term.mkConst c0, Term.mkConst c1)) of
           SOME ce => check ("ground counterexample empty env",
                             List.null (#assignment ce) andalso #lhsValue ce = 0 andalso #rhsValue ce = 1)
         | NONE => check ("ground distinct constants must fail", false))

      (* Validation error checks *)
      val () = check ("empty carrier rejected",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.makeFiniteAlgebra {
                          name = "bad", sign = sG,
                          carriers = [(aSort, Vector.fromList [])],
                          operations = [(c0, fn _ => 0), (c1, fn _ => 0)]
                        }))
      val () = check ("missing carrier rejected",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.makeFiniteAlgebra {
                          name = "bad", sign = s,
                          carriers = [(iSort, Vector.fromList ["0"])],
                          operations = [
                            (eqSym, fn _ => 0), (iteSym, fn _ => 0), (notSym, fn _ => 0)
                          ]
                        }))
      val () = check ("missing operation rejected",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.makeFiniteAlgebra {
                          name = "bad", sign = sG,
                          carriers = [(aSort, Vector.fromList ["0"])],
                          operations = [(c0, fn _ => 0)]
                        }))
      val () = check ("out-of-range operation rejected on construction",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.makeFiniteAlgebra {
                          name = "bad", sign = sG,
                          carriers = [(aSort, Vector.fromList ["0", "1"])],
                          operations = [(c0, fn _ => 2), (c1, fn _ => 0)]
                        }))
      val () = check ("evalTerm unbound var rejected",
                      raisesLogicError (fn () => UniversalAlgebra.evalTerm (msAlg, [], Term.Var vx)))
      val () = check ("evalTerm out-of-range env rejected",
                      raisesLogicError (fn () => UniversalAlgebra.evalTerm (msAlg, [(vx, 3)], Term.Var vx)))
      val () = check ("evalTerm conflicting env rejected",
                      raisesLogicError (fn () => UniversalAlgebra.evalTerm (msAlg, [(vx, 0), (vx, 1)], Term.Var vx)))
      val () = check ("elementName out-of-range rejected",
                      raisesLogicError (fn () => UniversalAlgebra.elementName (msAlg, bSort, 2)))
      val () = check ("checkEquationFinite mismatched sorts rejected",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.checkEquationFinite (msAlg, (Term.Var vx, Term.Var vb))))

      (* maxFiniteAssignments = 500000 DoS guard *)
      val () = check ("maxFiniteAssignments = 500000", UniversalAlgebra.maxFiniteAssignments = 500000)
      val (sBig, bigSort) = Signature.addSort (Signature.empty, "D")
      val (sBig, binSym) = Signature.addSymbol (sBig, {
        name = "op", argSorts = [bigSort, bigSort], resultSort = bigSort, props = [], syntax = NONE
      })
      val bigAlg = UniversalAlgebra.makeFiniteAlgebra {
        name = "Big10",
        sign = sBig,
        carriers = [(bigSort, Vector.tabulate (10, Int.toString))],
        operations = [(binSym, fn [a, b] => (a + b) mod 10 | _ => ~1)]
      }
      fun mkChain 0 = Term.Var (Term.mkVar ("v0", bigSort))
        | mkChain k = Term.App (binSym, [mkChain (k - 1), Term.Var (Term.mkVar ("v" ^ Int.toString k, bigSort))])
      (* 6 vars over carrier 10 => 10^6 = 1,000,000 > 500,000 *)
      val () = check ("10^6 assignments rejected by maxFiniteAssignments guard",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.checkEquationFinite (bigAlg, (mkChain 5, mkChain 5))))
      (* 20 vars over carrier 10 => 10^20 (tests IntInf overflow safety) *)
      val () = check ("10^20 assignments rejected without overflow",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.checkEquationFinite (bigAlg, (mkChain 19, mkChain 19))))
    in
      ()
    end

  (* ---- 2. Bounded Finite Countermodel Finder ---- *)

  fun verifyCountermodel (axioms : Term.equation list, goal : Term.equation,
                          ce : UniversalAlgebra.counterexample) : bool =
    let
      val alg = #algebra ce
      val allAxiomsHold =
        List.all (fn ax => not (Option.isSome (UniversalAlgebra.checkEquationFinite (alg, ax)))) axioms
      val lv = UniversalAlgebra.evalTerm (alg, #assignment ce, #1 goal)
      val rv = UniversalAlgebra.evalTerm (alg, #assignment ce, #2 goal)
    in
      allAxiomsHold andalso lv = #lhsValue ce andalso rv = #rhsValue ce andalso lv <> rv
    end

  fun testFindCountermodelSemigroupMonoidMagma () =
    let
      (* 1. Non-commutative semigroup (smallest order = 2) *)
      val (s1, sgSort) = Signature.addSort (Signature.empty, "S")
      val (s1, m1) = Signature.addSymbol (s1, {
        name = "mul", argSorts = [sgSort, sgSort], resultSort = sgSort, props = [], syntax = NONE
      })
      val sx = Term.Var (Term.mkVar ("x", sgSort))
      val sy = Term.Var (Term.mkVar ("y", sgSort))
      val sz = Term.Var (Term.mkVar ("z", sgSort))
      fun sm (a, b) = Term.App (m1, [a, b])
      val sgAxioms = [(sm (sm (sx, sy), sz), sm (sx, sm (sy, sz)))]
      val sgGoal = (sm (sx, sy), sm (sy, sx))
      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = s1, axioms = sgAxioms, goal = sgGoal,
                maxDomainSize = 4, maxStates = 5000
              } of
           SOME ce =>
             check ("non-commutative semigroup found at size 2",
                    UniversalAlgebra.carrierSize (#algebra ce, sgSort) = 2
                    andalso verifyCountermodel (sgAxioms, sgGoal, ce))
         | NONE => check ("non-commutative semigroup must be found", false))

      (* 2. Non-commutative monoid (smallest order = 3, since order-2 monoids are commutative) *)
      val (s2, moSort) = Signature.addSort (Signature.empty, "M")
      val (s2, e2) = Signature.addSymbol (s2, {
        name = "e", argSorts = [], resultSort = moSort, props = [], syntax = NONE
      })
      val (s2, m2) = Signature.addSymbol (s2, {
        name = "mul", argSorts = [moSort, moSort], resultSort = moSort, props = [], syntax = NONE
      })
      val mx = Term.Var (Term.mkVar ("x", moSort))
      val my = Term.Var (Term.mkVar ("y", moSort))
      val mz = Term.Var (Term.mkVar ("z", moSort))
      val me = Term.mkConst e2
      fun mm (a, b) = Term.App (m2, [a, b])
      val moAxioms = [
        (mm (me, mx), mx),
        (mm (mx, me), mx),
        (mm (mm (mx, my), mz), mm (mx, mm (my, mz)))
      ]
      val moGoal = (mm (mx, my), mm (my, mx))
      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = s2, axioms = moAxioms, goal = moGoal,
                maxDomainSize = 4, maxStates = 5000
              } of
           SOME ce =>
             check ("non-commutative monoid found at minimal size 3",
                    UniversalAlgebra.carrierSize (#algebra ce, moSort) = 3
                    andalso verifyCountermodel (moAxioms, moGoal, ce))
         | NONE => check ("non-commutative monoid must be found", false))

      (* 3. Non-associative commutative unital magma (smallest order = 3) *)
      val (s3, mgSort) = Signature.addSort (Signature.empty, "U")
      val (s3, e3) = Signature.addSymbol (s3, {
        name = "e", argSorts = [], resultSort = mgSort, props = [], syntax = NONE
      })
      val (s3, op3) = Signature.addSymbol (s3, {
        name = "star", argSorts = [mgSort, mgSort], resultSort = mgSort,
        props = [Signature.Commutative, Signature.Identity e3], syntax = NONE
      })
      val ux = Term.Var (Term.mkVar ("x", mgSort))
      val uy = Term.Var (Term.mkVar ("y", mgSort))
      val uz = Term.Var (Term.mkVar ("z", mgSort))
      fun uStar (a, b) = Term.App (op3, [a, b])
      val mgGoal = (uStar (uStar (ux, uy), uz), uStar (ux, uStar (uy, uz)))
      val mgCheckAxioms = [
        (uStar (ux, uy), uStar (uy, ux)),
        (uStar (Term.mkConst e3, ux), ux),
        (uStar (ux, Term.mkConst e3), ux)
      ]
      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = s3, axioms = [], goal = mgGoal,
                maxDomainSize = 4, maxStates = 5000
              } of
           SOME ce =>
             check ("non-associative commutative unital magma found at size 3",
                    UniversalAlgebra.carrierSize (#algebra ce, mgSort) = 3
                    andalso verifyCountermodel (mgCheckAxioms, mgGoal, ce))
         | NONE => check ("non-associative commutative unital magma must be found", false))

      (* Commutative property on signature prevents refuting commutativity *)
      val () =
        check ("declared Commutative prevents refuting commutativity",
               not (Option.isSome (UniversalAlgebra.findCountermodel {
                 sign = s3, axioms = [], goal = (uStar (ux, uy), uStar (uy, ux)),
                 maxDomainSize = 3, maxStates = 1000
               })))
    in
      ()
    end

  fun testFindCountermodelGroupAndHeyting () =
    let
      (* 1. Non-Abelian Group (order 6, S3) from ONLY the 3 minimal left-group axioms! *)
      val g = makeGroupSig false
      val gx = Term.Var (Term.mkVar ("x", #sort g))
      val gy = Term.Var (Term.mkVar ("y", #sort g))
      val gz = Term.Var (Term.mkVar ("z", #sort g))
      val ge = Term.mkConst (#e g)
      fun gMul (a, b) = Term.App (#mul g, [a, b])
      fun gInv a = Term.App (#inv g, [a])

      val grpAxioms3 = [
        (gMul (ge, gx), gx),
        (gMul (gInv gx, gx), ge),
        (gMul (gMul (gx, gy), gz), gMul (gx, gMul (gy, gz)))
      ]
      val grpAllAxioms = grpAxioms3 @ [
        (gMul (gx, ge), gx),
        (gMul (gx, gInv gx), ge)
      ]
      val grpGoal = (gMul (gx, gy), gMul (gy, gx))

      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = #sign g, axioms = grpAxioms3, goal = grpGoal,
                maxDomainSize = 6, maxStates = 10000
              } of
           SOME ce =>
             check ("non-Abelian group found at order 6 from 3 axioms",
                    UniversalAlgebra.carrierSize (#algebra ce, #sort g) = 6
                    andalso verifyCountermodel (grpAllAxioms, grpGoal, ce))
         | NONE => check ("non-Abelian group of order 6 must be found", false))

      (* Valid group theorem x * e = x cannot be refuted *)
      val () =
        check ("group theorem x*e=x unrefutable up to order 4",
               not (Option.isSome (UniversalAlgebra.findCountermodel {
                 sign = #sign g, axioms = grpAxioms3, goal = (gMul (gx, ge), gx),
                 maxDomainSize = 4, maxStates = 5000
               })))

      (* 2. Non-Boolean Heyting Algebra (order 3, H3) refuting LEM: join(x, impl(x, bot)) = top *)
      val (sh, hs) = Signature.addSort (Signature.empty, "H")
      val (sh, hBot) = Signature.addSymbol (sh, {
        name = "0", argSorts = [], resultSort = hs, props = [], syntax = NONE
      })
      val (sh, hTop) = Signature.addSymbol (sh, {
        name = "1", argSorts = [], resultSort = hs, props = [], syntax = NONE
      })
      val (sh, hMeet) = Signature.addSymbol (sh, {
        name = "meet", argSorts = [hs, hs], resultSort = hs,
        props = [Signature.Commutative, Signature.Associative, Signature.Idempotent, Signature.Identity hTop],
        syntax = NONE
      })
      val (sh, hJoin) = Signature.addSymbol (sh, {
        name = "join", argSorts = [hs, hs], resultSort = hs,
        props = [Signature.Commutative, Signature.Associative, Signature.Idempotent, Signature.Identity hBot],
        syntax = NONE
      })
      val (sh, hImpl) = Signature.addSymbol (sh, {
        name = "impl", argSorts = [hs, hs], resultSort = hs, props = [], syntax = NONE
      })
      val hx = Term.Var (Term.mkVar ("x", hs))
      val hy = Term.Var (Term.mkVar ("y", hs))
      val hz = Term.Var (Term.mkVar ("z", hs))
      val t0 = Term.mkConst hBot
      val t1 = Term.mkConst hTop
      fun mt (a, b) = Term.App (hMeet, [a, b])
      fun jn (a, b) = Term.App (hJoin, [a, b])
      fun im (a, b) = Term.App (hImpl, [a, b])

      val heytAxioms = [
        (mt (t0, hx), t0),
        (jn (t1, hx), t1),
        (mt (hx, jn (hx, hy)), hx),
        (jn (hx, mt (hx, hy)), hx),
        (im (hx, hx), t1),
        (mt (hx, im (hx, hy)), mt (hx, hy)),
        (mt (hy, im (hx, hy)), hy),
        (im (hx, mt (hy, hz)), mt (im (hx, hy), im (hx, hz)))
      ]
      val heytGoal = (jn (hx, im (hx, t0)), t1)

      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = sh, axioms = heytAxioms, goal = heytGoal,
                maxDomainSize = 4, maxStates = 5000
              } of
           SOME ce =>
             check ("non-Boolean Heyting algebra found at minimal size 3",
                    UniversalAlgebra.carrierSize (#algebra ce, hs) = 3
                    andalso verifyCountermodel (heytAxioms, heytGoal, ce))
         | NONE => check ("non-Boolean Heyting algebra must be found", false))

      (* 3. Edge cases & validation *)
      val () = check ("maxDomainSize = 1 returns NONE",
                      not (Option.isSome (UniversalAlgebra.findCountermodel {
                        sign = #sign g, axioms = [], goal = grpGoal,
                        maxDomainSize = 1, maxStates = 100
                      })))
      val () = check ("reflexive goal returns NONE",
                      not (Option.isSome (UniversalAlgebra.findCountermodel {
                        sign = #sign g, axioms = [], goal = (gx, gx),
                        maxDomainSize = 3, maxStates = 100
                      })))
      val () = check ("maxDomainSize = 0 raises LogicError",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.findCountermodel {
                          sign = #sign g, axioms = [], goal = grpGoal,
                          maxDomainSize = 0, maxStates = 100
                        }))
      val () = check ("maxStates = 0 raises LogicError",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.findCountermodel {
                          sign = #sign g, axioms = [], goal = grpGoal,
                          maxDomainSize = 2, maxStates = 0
                        }))
      val () = check ("tiny maxStates = 1 strictly respected",
                      not (Option.isSome (UniversalAlgebra.findCountermodel {
                        sign = #sign g, axioms = grpAxioms3, goal = grpGoal,
                        maxDomainSize = 6, maxStates = 1
                      })))

      (* Multi-sorted with singleton-forced auxiliary sort *)
      val (sm, sa) = Signature.addSort (Signature.empty, "A")
      val (sm, sb) = Signature.addSort (sm, "B")
      val (sm, proj) = Signature.addSymbol (sm, {
        name = "p", argSorts = [sa, sb], resultSort = sb, props = [], syntax = NONE
      })
      val va1 = Term.Var (Term.mkVar ("a1", sa))
      val va2 = Term.Var (Term.mkVar ("a2", sa))
      val vb1 = Term.Var (Term.mkVar ("b1", sb))
      val msAxioms = [(va1, va2)]
      val msGoal = (Term.App (proj, [va1, vb1]), vb1)
      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = sm, axioms = msAxioms, goal = msGoal,
                maxDomainSize = 3, maxStates = 1000
              } of
           SOME ce =>
             check ("multi-sorted with singleton aux sort found",
                    UniversalAlgebra.carrierSize (#algebra ce, sa) = 1
                    andalso UniversalAlgebra.carrierSize (#algebra ce, sb) = 2
                    andalso verifyCountermodel (msAxioms, msGoal, ce))
         | NONE => check ("multi-sorted countermodel must be found", false))
    in
      ()
    end

  (* ---- 3. Explainable Ground Congruence Closure & Proof Verification ---- *)

  fun checkExplainAndVerify (label : string, sig0 : Signature.t,
                             inputs : Term.equation vector,
                             st : UniversalAlgebra.cc_state,
                             lhs : Term.t, rhs : Term.t) : unit =
    let
      val () = check (label ^ " ccAreEqual", UniversalAlgebra.ccAreEqual (st, lhs, rhs))
    in
      case UniversalAlgebra.ccExplain (st, lhs, rhs) of
        NONE => check (label ^ " ccExplain returned SOME", false)
      | SOME pf =>
          let
            val (pl, pr) = UniversalAlgebra.verifyCcProof (sig0, inputs, pf)
          in
            check (label ^ " verified lhs=rhs",
                   Term.equal (pl, lhs) andalso Term.equal (pr, rhs))
          end
    end

  fun testCongruenceClosureGcdAndUnseen () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, jSort) = Signature.addSort (s, "j")
      val (s, aSym) = Signature.addSymbol (s, {name = "a", argSorts = [], resultSort = iSort, props = [], syntax = NONE})
      val (s, bSym) = Signature.addSymbol (s, {name = "b", argSorts = [], resultSort = iSort, props = [], syntax = NONE})
      val (s, cSym) = Signature.addSymbol (s, {name = "c", argSorts = [], resultSort = iSort, props = [], syntax = NONE})
      val (s, dSym) = Signature.addSymbol (s, {name = "d", argSorts = [], resultSort = iSort, props = [], syntax = NONE})
      val (s, fSym) = Signature.addSymbol (s, {name = "f", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE})
      val (s, gSym) = Signature.addSymbol (s, {name = "g", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE})
      val (s, hSym) = Signature.addSymbol (s, {name = "h", argSorts = [iSort], resultSort = jSort, props = [], syntax = NONE})

      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      val tc = Term.mkConst cSym
      val td = Term.mkConst dSym
      fun f t = Term.App (fSym, [t])
      fun g (u, v) = Term.App (gSym, [u, v])
      fun h t = Term.App (hSym, [t])
      fun fPow (0, t) = t
        | fPow (k, t) = f (fPow (k - 1, t))

      (* Classic gcd(3, 5) = 1: f^3(a) = a, f^5(a) = a => f(a) = a *)
      val eq0 = (fPow (3, ta), ta)
      val eq1 = (fPow (5, ta), ta)
      val inputsGcd = Vector.fromList [eq0, eq1]
      val st0 = UniversalAlgebra.ccEmpty s
      val st1 = UniversalAlgebra.ccAssert (st0, #1 eq0, #2 eq0)
      val st2 = UniversalAlgebra.ccAssert (st1, #1 eq1, #2 eq1)

      val () = check ("gcd before 2nd assert: f(a) <> a",
                      not (UniversalAlgebra.ccAreEqual (st1, f ta, ta)))
      val () = check ("gcd before 2nd assert: ccExplain NONE",
                      not (Option.isSome (UniversalAlgebra.ccExplain (st1, f ta, ta))))
      val () = checkExplainAndVerify ("gcd f(a)=a", s, inputsGcd, st2, f ta, ta)
      val () = checkExplainAndVerify ("gcd a=f(a)", s, inputsGcd, st2, ta, f ta)
      val () = checkExplainAndVerify ("gcd f^2(a)=a", s, inputsGcd, st2, fPow (2, ta), ta)
      val () = checkExplainAndVerify ("gcd unseen f^7(a)=a", s, inputsGcd, st2, fPow (7, ta), ta)
      val () = check ("gcd a <> b", not (UniversalAlgebra.ccAreEqual (st2, ta, tb)))

      (* Diamond, chains, unseen outer terms, and persistence *)
      val dInputs = Vector.fromList [
        (ta, tb),
        (tb, tc),
        (f tc, td)
      ]
      val dst0 = UniversalAlgebra.ccEmpty s
      val dst1 = UniversalAlgebra.ccAssert (dst0, ta, tb)
      val dst2 = UniversalAlgebra.ccAssert (dst1, tb, tc)
      val dst3 = UniversalAlgebra.ccAssert (dst2, f tc, td)

      (* Persistence: dst1 must not know a = c *)
      val () = check ("persistence dst1 does not know a=c",
                      not (UniversalAlgebra.ccAreEqual (dst1, ta, tc)))
      val () = check ("persistence dst0 does not know a=b",
                      not (UniversalAlgebra.ccAreEqual (dst0, ta, tb)))

      (* Unseen outer terms *)
      val () = checkExplainAndVerify ("unseen f(a)=f(b)", s, dInputs, dst3, f ta, f tb)
      val () = checkExplainAndVerify ("unseen f(a)=d via seen f(c)=d", s, dInputs, dst3, f ta, td)
      val () = checkExplainAndVerify ("nested unseen g(f(a), a)=g(d, c)",
                                      s, dInputs, dst3, g (f ta, ta), g (td, tc))
      val () = checkExplainAndVerify ("many-sorted unseen h(f(a))=h(d)",
                                      s, dInputs, dst3, h (f ta), h td)
      val () = checkExplainAndVerify ("reflexivity on unseen term",
                                      s, dInputs, dst3, g (td, tb), g (td, tb))
      val () = check ("unequal unseen terms g(a,a) <> g(a,d)",
                      not (UniversalAlgebra.ccAreEqual (dst3, g (ta, ta), g (ta, td))))
      val () = check ("different sorts return false/NONE",
                      not (UniversalAlgebra.ccAreEqual (dst3, ta, h ta))
                      andalso not (Option.isSome (UniversalAlgebra.ccExplain (dst3, ta, h ta))))

      (* Redundant assertions must preserve input indices *)
      val redInputs = Vector.fromList [
        (ta, ta),
        (ta, tb),
        (tb, ta),
        (tb, tc)
      ]
      val rst =
        Vector.foldl
          (fn ((l, r), acc) => UniversalAlgebra.ccAssert (acc, l, r))
          (UniversalAlgebra.ccEmpty s)
          redInputs
      val () = checkExplainAndVerify ("redundant assertions preserve input index",
                                      s, redInputs, rst, ta, tc)

      (* Error & tampering tests *)
      val vx = Term.Var (Term.mkVar ("x", iSort))
      val () = check ("ccAssert rejects non-ground",
                      raisesLogicError (fn () => UniversalAlgebra.ccAssert (dst0, vx, ta)))
      val () = check ("ccAssert rejects mismatched sorts",
                      raisesLogicError (fn () => UniversalAlgebra.ccAssert (dst0, ta, h ta)))
      val () = check ("ccAreEqual rejects non-ground",
                      raisesLogicError (fn () => UniversalAlgebra.ccAreEqual (dst0, vx, ta)))
      val () = check ("ccExplain rejects non-ground",
                      raisesLogicError (fn () => UniversalAlgebra.ccExplain (dst0, vx, ta)))

      val validP0 = UniversalAlgebra.CcInput (0, ta, tb)
      val validP1 = UniversalAlgebra.CcInput (1, tb, tc)
      val () = check ("verifyCcProof accepts valid trans",
                      let
                        val (l, r) = UniversalAlgebra.verifyCcProof (s, dInputs, UniversalAlgebra.CcTrans (validP0, validP1))
                      in
                        Term.equal (l, ta) andalso Term.equal (r, tc)
                      end)
      val () = check ("verifyCcProof rejects negative input idx",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs, UniversalAlgebra.CcInput (~1, ta, tb))))
      val () = check ("verifyCcProof rejects OOB input idx",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs, UniversalAlgebra.CcInput (3, ta, tb))))
      val () = check ("verifyCcProof rejects tampered input eq",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs, UniversalAlgebra.CcInput (0, tb, ta))))
      val () = check ("verifyCcProof rejects broken trans middle",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs,
                          UniversalAlgebra.CcTrans (validP0, UniversalAlgebra.CcRefl tc))))
      val () = check ("verifyCcProof rejects cong arity mismatch",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs,
                          UniversalAlgebra.CcCong (gSym, [validP0]))))
      val () = check ("verifyCcProof rejects cong sort mismatch",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs,
                          UniversalAlgebra.CcCong (fSym, [UniversalAlgebra.CcRefl (h ta)]))))
      val () = check ("verifyCcProof rejects non-ground CcRefl",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s, dInputs, UniversalAlgebra.CcRefl vx)))
    in
      ()
    end

  (* ---- 4. Birkhoff (1935) Equational Proof Checker ---- *)

  fun testBirkhoffProofsAndTampering () =
    let
      val g = makeGroupSig false
      val sigG = #sign g
      val gs = #sort g
      val vx = Term.mkVar ("x", gs)
      val vy = Term.mkVar ("y", gs)
      val vz = Term.mkVar ("z", gs)
      val x = Term.Var vx
      val y = Term.Var vy
      val z = Term.Var vz
      val te = Term.mkConst (#e g)
      fun mul (a, b) = Term.App (#mul g, [a, b])
      fun inv a = Term.App (#inv g, [a])

      val eqLeftId = (mul (te, x), x)
      val eqLeftInv = (mul (inv x, x), te)
      val eqAssoc = (mul (mul (x, y), z), mul (x, mul (y, z)))
      val axioms = [
        ("left_id", eqLeftId),
        ("left_inv", eqLeftInv),
        ("assoc", eqAssoc)
      ]

      val pLeftId = UniversalAlgebra.BAxiom ("left_id", eqLeftId)
      val pLeftInv = UniversalAlgebra.BAxiom ("left_inv", eqLeftInv)
      val pAssoc = UniversalAlgebra.BAxiom ("assoc", eqAssoc)

      fun chain [] = raise Signature.LogicError "empty chain"
        | chain [p] = p
        | chain (p :: ps) = UniversalAlgebra.BTrans (p, chain ps)

      fun subst (binds, p) = UniversalAlgebra.BSubst (Term.substFromList binds, p)

      (* Lemma 1: inv(x) * (x * y) = y *)
      val pfL1 = chain [
        UniversalAlgebra.BSym (subst ([(vx, inv x), (vy, x), (vz, y)], pAssoc)),
        UniversalAlgebra.BCong (#mul g, [pLeftInv, UniversalAlgebra.BRefl y]),
        subst ([(vx, y)], pLeftId)
      ]
      val (l1L, l1R) = UniversalAlgebra.verifyBirkhoffProof (sigG, axioms, pfL1)
      val () = check ("Birkhoff Lemma 1: inv(x)*(x*y)=y",
                      Term.equal (l1L, mul (inv x, mul (x, y))) andalso Term.equal (l1R, y))

      (* Lemma 2: inv(inv(x)) * e = x *)
      val pfL2 = chain [
        UniversalAlgebra.BCong (#mul g, [UniversalAlgebra.BRefl (inv (inv x)), UniversalAlgebra.BSym pLeftInv]),
        subst ([(vx, inv x), (vy, x)], pfL1)
      ]
      val (l2L, l2R) = UniversalAlgebra.verifyBirkhoffProof (sigG, axioms, pfL2)
      val () = check ("Birkhoff Lemma 2: inv(inv(x))*e=x",
                      Term.equal (l2L, mul (inv (inv x), te)) andalso Term.equal (l2R, x))

      (* Theorem 1: Right inverse x * inv(x) = e *)
      val pfRightInv = chain [
        UniversalAlgebra.BSym (subst ([(vx, mul (x, inv x))], pLeftId)),
        UniversalAlgebra.BCong (#mul g, [
          UniversalAlgebra.BSym (subst ([(vx, inv x)], pLeftInv)),
          UniversalAlgebra.BRefl (mul (x, inv x))
        ]),
        subst ([(vx, inv (inv x)), (vy, inv x), (vz, mul (x, inv x))], pAssoc),
        UniversalAlgebra.BCong (#mul g, [
          UniversalAlgebra.BRefl (inv (inv x)),
          subst ([(vy, inv x)], pfL1)
        ]),
        subst ([(vx, inv x)], pLeftInv)
      ]
      val (riL, riR) = UniversalAlgebra.verifyBirkhoffProof (sigG, axioms, pfRightInv)
      val () = check ("Birkhoff Theorem 1: x*inv(x)=e",
                      Term.equal (riL, mul (x, inv x)) andalso Term.equal (riR, te))

      (* Theorem 2: Right identity x * e = x *)
      val pfRightId = chain [
        UniversalAlgebra.BCong (#mul g, [UniversalAlgebra.BRefl x, UniversalAlgebra.BSym pLeftInv]),
        UniversalAlgebra.BSym (subst ([(vy, inv x), (vz, x)], pAssoc)),
        UniversalAlgebra.BCong (#mul g, [pfRightInv, UniversalAlgebra.BRefl x]),
        pLeftId
      ]
      val (ridL, ridR) = UniversalAlgebra.verifyBirkhoffProof (sigG, axioms, pfRightId)
      val () = check ("Birkhoff Theorem 2: x*e=x",
                      Term.equal (ridL, mul (x, te)) andalso Term.equal (ridR, x))

      (* Theorem 3: Double inverse inv(inv(x)) = x *)
      val pfDoubleInv = chain [
        UniversalAlgebra.BSym (subst ([(vx, inv (inv x))], pfRightId)),
        pfL2
      ]
      val (diL, diR) = UniversalAlgebra.verifyBirkhoffProof (sigG, axioms, pfDoubleInv)
      val () = check ("Birkhoff Theorem 3: inv(inv(x))=x",
                      Term.equal (diL, inv (inv x)) andalso Term.equal (diR, x))

      (* Many-sorted Birkhoff proof & ill-sorted substitution rejection *)
      val (ms, sA) = Signature.addSort (Signature.empty, "A")
      val (ms, sB) = Signature.addSort (ms, "B")
      val (ms, fAB) = Signature.addSymbol (ms, {
        name = "f", argSorts = [sA], resultSort = sB, props = [], syntax = NONE
      })
      val (ms, cA) = Signature.addSymbol (ms, {
        name = "cA", argSorts = [], resultSort = sA, props = [], syntax = NONE
      })
      val (ms, cB) = Signature.addSymbol (ms, {
        name = "cB", argSorts = [], resultSort = sB, props = [], syntax = NONE
      })
      val va = Term.mkVar ("a", sA)
      val vb = Term.mkVar ("b", sB)
      val msAx = [("fa_eq", (Term.App (fAB, [Term.Var va]), Term.mkConst cB))]
      val msPf = UniversalAlgebra.BSubst (
        Term.singletonSubst (va, Term.mkConst cA),
        UniversalAlgebra.BAxiom ("fa_eq", (Term.App (fAB, [Term.Var va]), Term.mkConst cB))
      )
      val (ml, mr) = UniversalAlgebra.verifyBirkhoffProof (ms, msAx, msPf)
      val () = check ("many-sorted Birkhoff BSubst valid",
                      Term.equal (ml, Term.App (fAB, [Term.mkConst cA]))
                      andalso Term.equal (mr, Term.mkConst cB))

      (* Tampering / invalid Birkhoff proof rejection *)
      val () = check ("rejects unknown axiom name",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (sigG, axioms,
                          UniversalAlgebra.BAxiom ("comm", (mul (x, y), mul (y, x))))))
      val () = check ("rejects forged equation under existing axiom name",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (sigG, axioms,
                          UniversalAlgebra.BAxiom ("left_id", (mul (x, te), x)))))
      val () = check ("rejects broken BTrans middle term",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (sigG, axioms,
                          UniversalAlgebra.BTrans (pLeftId, pLeftInv))))
      val () = check ("rejects BCong arity mismatch",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (sigG, axioms,
                          UniversalAlgebra.BCong (#mul g, [pLeftId]))))
      val () = check ("rejects BCong argument sort mismatch",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (ms, msAx,
                          UniversalAlgebra.BCong (fAB, [UniversalAlgebra.BRefl (Term.mkConst cB)]))))
      val () = check ("rejects ill-sorted BSubst",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (ms, msAx,
                          UniversalAlgebra.BSubst (
                            Term.singletonSubst (va, Term.mkConst cB),
                            UniversalAlgebra.BRefl (Term.Var va)))))
      val () = check ("rejects ill-sorted axiom even if present in axiom list",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (ms,
                          [("bad", (Term.Var va, Term.Var vb))],
                          UniversalAlgebra.BAxiom ("bad", (Term.Var va, Term.Var vb)))))
    in
      ()
    end

  (* ---- 5. Edge Cases: Large Non-Tabulated Ops, Signature Props & Stress CC ---- *)

  fun testEdgeCasesLargeOpsPropsAndStressCc () =
    let
      (* Large non-tabulated ternary op: 20^3 = 8000 > maxPrecomputeTable (4096) *)
      val (sL, dSort) = Signature.addSort (Signature.empty, "D")
      val (sL, triSym) = Signature.addSymbol (sL, {
        name = "tri", argSorts = [dSort, dSort, dSort], resultSort = dSort, props = [], syntax = NONE
      })
      val bigGood = UniversalAlgebra.makeFiniteAlgebra {
        name = "BigTriGood",
        sign = sL,
        carriers = [(dSort, Vector.tabulate (20, Int.toString))],
        operations = [(triSym, fn [a, b, c] => (a + 2 * b + 3 * c) mod 20 | _ => ~1)]
      }
      val vx = Term.mkVar ("x", dSort)
      val vy = Term.mkVar ("y", dSort)
      val vz = Term.mkVar ("z", dSort)
      val triTerm = Term.App (triSym, [Term.Var vx, Term.Var vy, Term.Var vz])
      val () = check ("large non-tabulated op evalTerm valid",
                      UniversalAlgebra.evalTerm (bigGood, [(vx, 5), (vy, 7), (vz, 9)], triTerm)
                      = (5 + 14 + 27) mod 20)

      val bigBad = UniversalAlgebra.makeFiniteAlgebra {
        name = "BigTriBad",
        sign = sL,
        carriers = [(dSort, Vector.tabulate (20, Int.toString))],
        operations = [(triSym, fn [a, b, c] => if a = 1 andalso b = 2 andalso c = 3 then 99 else 0 | _ => ~1)]
      }
      val () = check ("large non-tabulated op out-of-range caught at evalTerm",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.evalTerm (bigBad, [(vx, 1), (vy, 2), (vz, 3)], triTerm)))

      (* Duplicate carrier / duplicate op / unknown sort validation *)
      val (_, extraSort) = Signature.addSort (sL, "Extra")
      val () = check ("duplicate carrier rejected",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.makeFiniteAlgebra {
                          name = "dupC", sign = sL,
                          carriers = [(dSort, Vector.fromList ["0"]), (dSort, Vector.fromList ["0"])],
                          operations = [(triSym, fn _ => 0)]
                        }))
      val () = check ("duplicate operation rejected",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.makeFiniteAlgebra {
                          name = "dupO", sign = sL,
                          carriers = [(dSort, Vector.fromList ["0"])],
                          operations = [(triSym, fn _ => 0), (triSym, fn _ => 0)]
                        }))
      val () = check ("unknown sort carrierSize rejected",
                      raisesLogicError (fn () => UniversalAlgebra.carrierSize (bigGood, extraSort)))

      (* Non-Abelian Group via declared Associative + Identity signature props *)
      val gp = makeGroupSig true
      val gx = Term.Var (Term.mkVar ("x", #sort gp))
      val gy = Term.Var (Term.mkVar ("y", #sort gp))
      val ge = Term.mkConst (#e gp)
      fun gMul (a, b) = Term.App (#mul gp, [a, b])
      fun gInv a = Term.App (#inv gp, [a])
      val gpAxioms = [(gMul (gInv gx, gx), ge)]
      val gpGoal = (gMul (gx, gy), gMul (gy, gx))
      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = #sign gp, axioms = gpAxioms, goal = gpGoal,
                maxDomainSize = 6, maxStates = 10000
              } of
           SOME ce =>
             check ("group with signature Associative+Identity props finds order-6 non-Abelian group",
                    UniversalAlgebra.carrierSize (#algebra ce, #sort gp) = 6
                    andalso verifyCountermodel (gpAxioms, gpGoal, ce))
         | NONE => check ("group with signature props must find order-6 countermodel", false))

      (* Ground goal refutation (0 variables) *)
      val (sGr, grSort) = Signature.addSort (Signature.empty, "G")
      val (sGr, cA) = Signature.addSymbol (sGr, {name = "a", argSorts = [], resultSort = grSort, props = [], syntax = NONE})
      val (sGr, cB) = Signature.addSymbol (sGr, {name = "b", argSorts = [], resultSort = grSort, props = [], syntax = NONE})
      val () =
        (case UniversalAlgebra.findCountermodel {
                sign = sGr, axioms = [], goal = (Term.mkConst cA, Term.mkConst cB),
                maxDomainSize = 3, maxStates = 100
              } of
           SOME ce =>
             check ("ground goal refutation succeeds with empty assignment",
                    List.null (#assignment ce) andalso #lhsValue ce <> #rhsValue ce)
         | NONE => check ("ground goal refutation must succeed", false))

      (* Exact doctest example from universal_algebra_sig.sml *)
      val () =
        check ("signature doctest example",
               let
                 val (s, i) = Signature.addSort (Signature.empty, "i")
                 val (s, a) = Signature.addSymbol (s, {
                   name = "a", argSorts = [], resultSort = i, props = [], syntax = NONE
                 })
                 val (s, b) = Signature.addSymbol (s, {
                   name = "b", argSorts = [], resultSort = i, props = [], syntax = NONE
                 })
                 val st = UniversalAlgebra.ccAssert (UniversalAlgebra.ccEmpty s, Term.mkConst a, Term.mkConst b)
               in
                 UniversalAlgebra.ccAreEqual (st, Term.mkConst b, Term.mkConst a)
               end)

      (* Stress congruence closure: alternating tree merges, repeated subterms, deep proof forest re-rooting *)
      val (sC, cs) = Signature.addSort (Signature.empty, "C")
      fun addC (sig0, name) =
        Signature.addSymbol (sig0, {name = name, argSorts = [], resultSort = cs, props = [], syntax = NONE})
      val (sC, k0) = addC (sC, "k0")
      val (sC, k1) = addC (sC, "k1")
      val (sC, k2) = addC (sC, "k2")
      val (sC, k3) = addC (sC, "k3")
      val (sC, k4) = addC (sC, "k4")
      val (sC, k5) = addC (sC, "k5")
      val (sC, f1) = Signature.addSymbol (sC, {name = "f", argSorts = [cs], resultSort = cs, props = [], syntax = NONE})
      val (sC, g2) = Signature.addSymbol (sC, {name = "g", argSorts = [cs, cs], resultSort = cs, props = [], syntax = NONE})
      val t0 = Term.mkConst k0
      val t1 = Term.mkConst k1
      val t2 = Term.mkConst k2
      val t3 = Term.mkConst k3
      val t4 = Term.mkConst k4
      val t5 = Term.mkConst k5
      fun f t = Term.App (f1, [t])
      fun g (u, v) = Term.App (g2, [u, v])

      (* Build two separate chains (k0=k1=k2) and (k3=k4=k5), plus nested repeated-subterm congruences *)
      val stressEqs = [
        (t0, t1),
        (t1, t2),
        (t3, t4),
        (t4, t5),
        (g (f t0, f t0), t3),
        (t2, t5),
        (g (f t4, f t1), f t5)
      ]
      val stressVec = Vector.fromList stressEqs
      val stressSt =
        List.foldl
          (fn ((l, r), acc) => UniversalAlgebra.ccAssert (acc, l, r))
          (UniversalAlgebra.ccEmpty sC)
          stressEqs

      val () = checkExplainAndVerify ("stress cc k0 = f(k3)", sC, stressVec, stressSt, t0, f t3)
      val () = checkExplainAndVerify ("stress cc f(k2) = g(f(k5), f(k0))",
                                      sC, stressVec, stressSt, f t2, g (f t5, f t0))
      val () = checkExplainAndVerify ("stress cc unseen g(f(f(k0)), k4) = g(f(k2), f(k1))",
                                      sC, stressVec, stressSt, g (f (f t0), t4), g (f t2, f t1))
    in
      ()
    end

  (* ---- 6. Audit Regressions: Proof Tree Bomb Guards & Commutative AllDiff ---- *)

  fun testAuditRegressions () =
    let
      (* Exponential shared-DAG CcCong/BCong and excessive depth proof trees rejected cleanly *)
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, aSym) = Signature.addSymbol (s0, {
        name = "a", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s2, uSym) = Signature.addSymbol (s1, {
        name = "u", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, bSym) = Signature.addSymbol (s2, {
        name = "b", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val ta = Term.mkConst aSym

      fun mkDeepUnaryCc (0, p) = p
        | mkDeepUnaryCc (k, p) = mkDeepUnaryCc (k - 1, UniversalAlgebra.CcCong (uSym, [p]))
      fun mkDagBinCc (0, p) = p
        | mkDagBinCc (k, p) = mkDagBinCc (k - 1, UniversalAlgebra.CcCong (bSym, [p, p]))

      fun mkDeepUnaryBirk (0, p) = p
        | mkDeepUnaryBirk (k, p) = mkDeepUnaryBirk (k - 1, UniversalAlgebra.BCong (uSym, [p]))
      fun mkDagBinBirk (0, p) = p
        | mkDagBinBirk (k, p) = mkDagBinBirk (k - 1, UniversalAlgebra.BCong (bSym, [p, p]))

      val emptyEqVec : Term.equation vector = Vector.fromList []
      val () = check ("verifyCcProof rejects deep unary CcCong > maxTermDepth",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s3, emptyEqVec,
                          mkDeepUnaryCc (1030, UniversalAlgebra.CcRefl ta))))
      val () = check ("verifyCcProof rejects exponential DAG CcCong > maxTermNodes early",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyCcProof (s3, emptyEqVec,
                          mkDagBinCc (24, UniversalAlgebra.CcRefl ta))))
      val () = check ("verifyBirkhoffProof rejects deep unary BCong > maxTermDepth",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (s3, [],
                          mkDeepUnaryBirk (1030, UniversalAlgebra.BRefl ta))))
      val () = check ("verifyBirkhoffProof rejects exponential DAG BCong > maxTermNodes early",
                      raisesLogicError (fn () =>
                        UniversalAlgebra.verifyBirkhoffProof (s3, [],
                          mkDagBinBirk (24, UniversalAlgebra.BRefl ta))))

      (* Commutative Latin-square / Abelian group countermodel (skips duplicate col AllDiff) *)
      val (sa0, abSort) = Signature.addSort (Signature.empty, "Ab")
      val (sa1, abZero) = Signature.addSymbol (sa0, {
        name = "0", argSorts = [], resultSort = abSort, props = [], syntax = NONE
      })
      val (sa2, abNeg) = Signature.addSymbol (sa1, {
        name = "neg", argSorts = [abSort], resultSort = abSort, props = [], syntax = NONE
      })
      val (sa3, abAdd) = Signature.addSymbol (sa2, {
        name = "add", argSorts = [abSort, abSort], resultSort = abSort,
        props = [Signature.Commutative, Signature.Associative, Signature.Identity abZero],
        syntax = NONE
      })
      val ax = Term.Var (Term.mkVar ("x", abSort))
      val tZero = Term.mkConst abZero
      val abAxioms = [(Term.App (abAdd, [Term.App (abNeg, [ax]), ax]), tZero)]
      val abGoal = (Term.App (abAdd, [ax, ax]), tZero)
      val () =
        case UniversalAlgebra.findCountermodel {
               sign = sa3, axioms = abAxioms, goal = abGoal,
               maxDomainSize = 4, maxStates = 5000
             } of
          SOME ce =>
            check ("commutative Abelian group refutes x+x=0 at minimal size 3",
                   UniversalAlgebra.carrierSize (#algebra ce, abSort) = 3
                   andalso verifyCountermodel (abAxioms, abGoal, ce))
        | NONE => check ("commutative Abelian group countermodel must be found", false)
    in
      ()
    end

  val tests =
    Test.describe "logic/universal_algebra"
      [Test.it "finite-algebras-groups-v4-s3" testFiniteAlgebrasGroups,
       Test.it "finite-algebras-ring-bool-heyting" testFiniteAlgebrasRingBoolHeyting,
       Test.it "finite-algebras-many-sorted-and-guards" testFiniteAlgebraManySortedAndGuards,
       Test.it "find-countermodel-semigroup-monoid-magma" testFindCountermodelSemigroupMonoidMagma,
       Test.it "find-countermodel-group-and-heyting" testFindCountermodelGroupAndHeyting,
       Test.it "congruence-closure-gcd-unseen-and-tamper" testCongruenceClosureGcdAndUnseen,
       Test.it "birkhoff-group-proofs-and-tamper" testBirkhoffProofsAndTampering,
       Test.it "edge-cases-large-ops-props-and-stress-cc" testEdgeCasesLargeOpsPropsAndStressCc,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LogicUniversalAlgebraTestsMain =
  Main (struct val name = "logic/universal_algebra" val tests = LogicUniversalAlgebraTests.tests end)
val () = LogicUniversalAlgebraTestsMain.main ()
