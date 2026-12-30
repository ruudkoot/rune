(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg math/group math/ncalg math/rep math/lie *)
(* Pillar 3 Milestone P3.M5a: GroupOfLieType (H113) comprehensive acceptance,
   Bruhat associativity, Chevalley/Steinberg/Suzuki/Ree commutator & order
   verification, Kostant Z-admissible representations, morphisms, and 16 MiB
   fixed-heap test suite. *)

structure GroupOfLieTypeTest =
struct
  structure E = MathError
  structure Q = Rational
  structure MM = MathMap
  structure RC = RingCtx
  structure FF = FiniteField
  structure G = GroupOfLieType

  val bdg = LieBudget.strict16MiB
  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val z3 = IntInf.fromInt 3
  val z5 = IntInf.fromInt 5
  fun zi n = IntInf.fromInt n

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn E.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun expectInt (label, actual, expected) =
    Expect.that (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
                 actual = expected)

  fun expectIntInf (label, actual, expected) =
    Expect.that (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
                 actual = expected)

  fun drawFinite (ffCtx : 'k RC.finite_field_ctx) : Random.gen -> 'k * Random.gen =
    valOf (#randomOpt (RC.finiteFieldCaps ffCtx))

  fun drawRat (rng : Random.gen) : Q.t * Random.gen =
    let
      val (num, rng1) = Random.int (~3, 3) rng
      val (den, rng2) = Random.int (1, 3) rng1
    in
      (Q.make (zi num, zi den), rng2)
    end

  fun sampleRandoms (g : 'k G.t, drawS : Random.gen -> 'k * Random.gen, seed : Word64.word, count : int) : 'k G.elt list =
    let
      fun lp (k, rng, acc) =
        if k <= 0 then List.rev acc
        else
          let val (e, rng') = G.random bdg (rng, drawS, g) in
            lp (k - 1, rng', e :: acc)
          end
    in
      lp (count, Random.fromSeed seed, [])
    end

  (* Check group axioms (associativity, inverses, identity, powers, conjugate, commutator) on sample elements *)
  fun verifyGroupLaws (label : string, g : 'k G.t, elems : 'k G.elt list) : unit =
    let
      val idE = G.identity g
      val vec = Vector.fromList elems
      val n = Vector.length vec
      val () = Expect.that (label ^ ": identity isIdentity", G.isIdentity (g, idE))
      fun checkUnary i =
        if i >= n then ()
        else
          let
            val a = Vector.sub (vec, i)
            val aInv = G.inv bdg (g, a)
            val leftId = G.mul bdg (g, idE, a)
            val rightId = G.mul bdg (g, a, idE)
            val prodR = G.mul bdg (g, a, aInv)
            val prodL = G.mul bdg (g, aInv, a)
            val pow3 = G.pow bdg (g, a, zi 3)
            val mul3 = G.mul bdg (g, G.mul bdg (g, a, a), a)
            val powM2 = G.pow bdg (g, a, zi ~2)
            val mulM2 = G.mul bdg (g, aInv, aInv)
            val bf = G.bruhatForm (g, a)
            val roundTrip = G.fromBruhat (g, bf)
          in
            Expect.that (label ^ ": 1*a = a", G.equal (g, leftId, a));
            Expect.that (label ^ ": a*1 = a", G.equal (g, rightId, a));
            Expect.that (label ^ ": a*a^-1 = 1", G.isIdentity (g, prodR));
            Expect.that (label ^ ": a^-1*a = 1", G.isIdentity (g, prodL));
            Expect.that (label ^ ": a^3 = a*a*a", G.equal (g, pow3, mul3));
            Expect.that (label ^ ": a^-2 = a^-1*a^-1", G.equal (g, powM2, mulM2));
            Expect.that (label ^ ": fromBruhat o bruhatForm = id", G.equal (g, roundTrip, a));
            checkUnary (i + 1)
          end
      fun checkTriples i =
        if i >= n then ()
        else
          let
            val a = Vector.sub (vec, i)
            val b = Vector.sub (vec, (i + 1) mod n)
            val c = Vector.sub (vec, (i + 2) mod n)
            val lhs = G.mul bdg (g, G.mul bdg (g, a, b), c)
            val rhs = G.mul bdg (g, a, G.mul bdg (g, b, c))
            val abInv = G.inv bdg (g, G.mul bdg (g, a, b))
            val bInvAInv = G.mul bdg (g, G.inv bdg (g, b), G.inv bdg (g, a))
            val conj = G.conjugate bdg (g, a, b)
            val conjDirect = G.mul bdg (g, G.mul bdg (g, G.inv bdg (g, b), a), b)
            val comm = G.commutator bdg (g, a, b)
            val commDirect = G.mul bdg (g, G.mul bdg (g, G.inv bdg (g, a), G.inv bdg (g, b)), G.mul bdg (g, a, b))
          in
            Expect.that (label ^ ": (ab)c = a(bc)", G.equal (g, lhs, rhs));
            Expect.that (label ^ ": (ab)^-1 = b^-1 a^-1", G.equal (g, abInv, bInvAInv));
            Expect.that (label ^ ": conjugate", G.equal (g, conj, conjDirect));
            Expect.that (label ^ ": commutator", G.equal (g, comm, commDirect));
            checkTriples (i + 1)
          end
    in
      checkUnary 0;
      if n >= 1 then checkTriples 0 else ()
    end

  (* Exhaustive BFS group order count via Bruhat multiplication for small finite groups *)
  fun enumerateGroupOrder (g : 'k G.t, maxCount : int) : int =
    let
      val gens = G.generators g
      val idE = G.identity g
      val gCtx = G.groupCtx bdg g
      val cmp = #compare gCtx
      datatype 'a set = Leaf | Node of int * 'a * 'a set * 'a set
      fun ht Leaf = 0 | ht (Node (h, _, _, _)) = h
      fun mk (k, l, r) = Node ((if ht l > ht r then ht l else ht r) + 1, k, l, r)
      fun rotL (Node (_, k, l, Node (_, rk, rl, rr))) = mk (rk, mk (k, l, rl), rr) | rotL t = t
      fun rotR (Node (_, k, Node (_, lk, ll, lr), r)) = mk (lk, ll, mk (k, lr, r)) | rotR t = t
      fun bal (k, l, r) =
        let val d = ht l - ht r in
          if d > 1 then
            (case l of Node (_, _, ll, lr) =>
               if ht ll >= ht lr then rotR (mk (k, l, r)) else rotR (mk (k, rotL l, r))
             | Leaf => mk (k, l, r))
          else if d < ~1 then
            (case r of Node (_, _, rl, rr) =>
               if ht rr >= ht rl then rotL (mk (k, l, r)) else rotL (mk (k, l, rotR r))
             | Leaf => mk (k, l, r))
          else mk (k, l, r)
        end
      fun mem (Leaf, _) = false
        | mem (Node (_, k, l, r), x) =
            case cmp (x, k) of EQUAL => true | LESS => mem (l, x) | GREATER => mem (r, x)
      fun ins (Leaf, x) = Node (1, x, Leaf, Leaf)
        | ins (Node (_, k, l, r), x) =
            case cmp (x, k) of EQUAL => Node (ht (Node (0, k, l, r)), k, l, r)
            | LESS => bal (k, ins (l, x), r)
            | GREATER => bal (k, l, ins (r, x))
      fun bfs ([], _, cnt) = cnt
        | bfs (cur :: qs, seen, cnt) =
            if cnt > maxCount then cnt
            else
              let
                fun stepGens ([], qAcc, sAcc, cAcc) = (qAcc, sAcc, cAcc)
                  | stepGens (gen :: gs, qAcc, sAcc, cAcc) =
                      let val nxt = G.mul bdg (g, cur, gen) in
                        if mem (sAcc, nxt) then stepGens (gs, qAcc, sAcc, cAcc)
                        else stepGens (gs, nxt :: qAcc, ins (sAcc, nxt), cAcc + 1)
                      end
                val (qs', seen', cnt') = stepGens (gens, qs, seen, cnt)
              in
                bfs (qs', seen', cnt')
              end
    in
      bfs ([idE], ins (Leaf, idE), 1)
    end

  (* Verify Chevalley commutator identity [x_a(t), x_b(u)] = prod chevalleyCommutator(a, t, b, u)
     on ALL non-opposite root pairs (a, b) in 0..2*N-1! *)
  fun verifyAllChevalleyCommutators (label : string, g : 'k G.t, tVal : 'k, uVal : 'k) : unit =
    let
      val rd = G.rootDatum g
      val rs = RootDatum.rootSystem rd
      val nTot = RootDatum.numRoots rd
      fun loopA a =
        if a >= nTot then ()
        else
          let
            val xa = G.rootSubgroupElt (g, a, tVal)
            val negA = RootSys.negateRootIndex (rs, a)
            fun loopB b =
              if b >= nTot then ()
              else if b = negA then loopB (b + 1)
              else
                let
                  val xb = G.rootSubgroupElt (g, b, uVal)
                  val lhs = G.commutator bdg (g, xa, xb)
                  val factors = G.chevalleyCommutator (g, a, tVal, b, uVal)
                  val rhs =
                    List.foldl (fn ({rootIdx, param}, acc) =>
                      G.mul bdg (g, acc, G.rootSubgroupElt (g, rootIdx, param)))
                      (G.identity g) factors
                in
                  Expect.that
                    (label ^ ": [x_" ^ Int.toString a ^ ", x_" ^ Int.toString b ^ "] matches formula",
                     G.equal (g, lhs, rhs));
                  loopB (b + 1)
                end
          in
            loopB 0;
            loopA (a + 1)
          end
    in
      loopA 0
    end

  (* ---- 1. Split Chevalley Groups: A2(Q), A2(F5), B2(F3), G2(F2), G2(F3), D4(F2), F4(F2) ---- *)

  fun testSplitChevalleyGroups () =
    let
      val f2 = FF.init (z2, 1)
      val ff2 = FF.finiteFieldCtx f2
      val f3 = FF.init (z3, 1)
      val ff3 = FF.finiteFieldCtx f3
      val f5 = FF.init (z5, 1)
      val ff5 = FF.finiteFieldCtx f5

      (* A2(Q) SC and Adjoint *)
      val gA2Q = G.make bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), RC.ratFieldCtx)
      val gA2QAdj = G.fromName bdg ("A2", RC.ratFieldCtx)
      val () = Expect.that ("A2(Q) rank=2, not twisted", G.rank gA2Q = 2 andalso not (G.isTwisted gA2Q))
      val () = verifyGroupLaws ("A2(Q) SC", gA2Q, sampleRandoms (gA2Q, drawRat, 0w101, 6))
      val () = verifyGroupLaws ("A2(Q) Adj", gA2QAdj, sampleRandoms (gA2QAdj, drawRat, 0w102, 6))
      val () = verifyAllChevalleyCommutators ("A2(Q)", gA2Q, Q.make (z2, z3), Q.make (zi ~5, z2))

      (* Braid relation in A2(Q): n_1 n_2 n_1 = n_2 n_1 n_2 and n_1^2 = h_{a1}(-1) *)
      val n1A2 = G.weylElt (gA2Q, Vector.fromList [1])
      val n2A2 = G.weylElt (gA2Q, Vector.fromList [2])
      val () = Expect.that ("A2 braid n1*n2*n1 = n2*n1*n2",
        G.equal (gA2Q,
          G.mul bdg (gA2Q, G.mul bdg (gA2Q, n1A2, n2A2), n1A2),
          G.mul bdg (gA2Q, G.mul bdg (gA2Q, n2A2, n1A2), n2A2)))
      val () = Expect.that ("A2 n1^2 = h(-1, 1)",
        G.equal (gA2Q,
          G.mul bdg (gA2Q, n1A2, n1A2),
          G.torusElt (gA2Q, Vector.fromList [Q.fromInt ~1, Q.one])))

      (* A2(F5) *)
      val gA2F5SC = G.overFiniteField bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), ff5)
      val gA2F5Adj = G.overFiniteField bdg (RootDatum.fromName bdg ("A2", RootDatum.Adjoint), ff5)
      val () = verifyGroupLaws ("A2(F5) SC", gA2F5SC, sampleRandoms (gA2F5SC, drawFinite ff5, 0w201, 8))
      val () = verifyGroupLaws ("A2(F5) Adj", gA2F5Adj, sampleRandoms (gA2F5Adj, drawFinite ff5, 0w202, 8))
      val () = verifyAllChevalleyCommutators ("A2(F5)", gA2F5SC, FF.ofInt (f5, z2), FF.ofInt (f5, z3))
      val () = expectIntInf ("|SL_3(5)|", G.orderFinite (gA2F5SC, z5), zi 372000)
      val () = expectIntInf ("|PSL_3(5)|", G.orderFinite (gA2F5Adj, z5), zi 372000) (* gcd(3, 4) = 1 *)
      val () = expectIntInf ("|SL_3(4)|", G.orderFinite (gA2F5SC, zi 4), zi 60480)
      val () = expectIntInf ("|PSL_3(4)|", G.orderFinite (gA2F5Adj, zi 4), zi 20160) (* gcd(3, 3) = 3 *)

      (* Exact enumeration checks on small split groups: A1(F2)=S3(6), A1(F3) SC=SL2(3)(24), A2(F2)=PSL3(2)(168) *)
      val gA1F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("A1", RootDatum.SC), ff2)
      val gA1F3SC = G.overFiniteField bdg (RootDatum.fromName bdg ("A1", RootDatum.SC), ff3)
      val gA2F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), ff2)
      val () = expectInt ("exact |SL_2(2)| = 6 via Bruhat BFS", enumerateGroupOrder (gA1F2, 50), 6)
      val () = expectInt ("exact |SL_2(3)| = 24 via Bruhat BFS", enumerateGroupOrder (gA1F3SC, 50), 24)
      val () = expectInt ("exact |GL_3(2)| = 168 via Bruhat BFS", enumerateGroupOrder (gA2F2, 250), 168)

      (* B2(F3) SC and Adjoint *)
      val gB2F3SC = G.overFiniteField bdg (RootDatum.fromName bdg ("B2", RootDatum.SC), ff3)
      val gB2F3Adj = G.overFiniteField bdg (RootDatum.fromName bdg ("B2", RootDatum.Adjoint), ff3)
      val () = verifyGroupLaws ("B2(F3) SC", gB2F3SC, sampleRandoms (gB2F3SC, drawFinite ff3, 0w301, 8))
      val () = verifyGroupLaws ("B2(F3) Adj", gB2F3Adj, sampleRandoms (gB2F3Adj, drawFinite ff3, 0w302, 8))
      val () = verifyAllChevalleyCommutators ("B2(F3)", gB2F3SC, FF.ofInt (f3, z1), FF.ofInt (f3, z2))
      val n1B2 = G.weylElt (gB2F3SC, Vector.fromList [1])
      val n2B2 = G.weylElt (gB2F3SC, Vector.fromList [2])
      val () = Expect.that ("B2 braid (n1 n2)^2 = (n2 n1)^2",
        G.equal (gB2F3SC,
          G.pow bdg (gB2F3SC, G.mul bdg (gB2F3SC, n1B2, n2B2), z2),
          G.pow bdg (gB2F3SC, G.mul bdg (gB2F3SC, n2B2, n1B2), z2)))
      val () = expectIntInf ("|Sp_4(3)|", G.orderFinite (gB2F3SC, z3), zi 51840)
      val () = expectIntInf ("|PSp_4(3)|", G.orderFinite (gB2F3Adj, z3), zi 25920)

      (* G2(F2) and G2(F3) *)
      val gG2F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), ff2)
      val gG2F3 = G.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), ff3)
      val () = expectIntInf ("|G2(2)| = 12096", G.orderFinite (gG2F2, z2), zi 12096)
      val () = expectIntInf ("|G2(3)| = 4245696", G.orderFinite (gG2F3, z3), zi 4245696)
      val () = verifyGroupLaws ("G2(F2)", gG2F2, sampleRandoms (gG2F2, drawFinite ff2, 0w401, 8))
      val () = verifyGroupLaws ("G2(F3)", gG2F3, sampleRandoms (gG2F3, drawFinite ff3, 0w402, 8))
      val () = verifyAllChevalleyCommutators ("G2(F2)", gG2F2, FF.one f2, FF.one f2)
      val () = verifyAllChevalleyCommutators ("G2(F3)", gG2F3, FF.ofInt (f3, z2), FF.ofInt (f3, z1))
      (* Also check G2(Q) ALL 12x11 Chevalley commutators in char 0 (tests exact factors of 2 and 3!) *)
      val gG2Q = G.fromName bdg ("G2", RC.ratFieldCtx)
      val () = verifyAllChevalleyCommutators ("G2(Q)", gG2Q, Q.make (z2, z3), Q.make (zi ~3, z5))
      val n1G2 = G.weylElt (gG2Q, Vector.fromList [1])
      val n2G2 = G.weylElt (gG2Q, Vector.fromList [2])
      val () = Expect.that ("G2 braid (n1 n2)^3 = (n2 n1)^3",
        G.equal (gG2Q,
          G.pow bdg (gG2Q, G.mul bdg (gG2Q, n1G2, n2G2), z3),
          G.pow bdg (gG2Q, G.mul bdg (gG2Q, n2G2, n1G2), z3)))

      (* D4(F2) and F4(F2) *)
      val gD4F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("D4", RootDatum.SC), ff2)
      val gD4F3SC = G.overFiniteField bdg (RootDatum.fromName bdg ("D4", RootDatum.SC), ff3)
      val gD4F3Adj = G.overFiniteField bdg (RootDatum.fromName bdg ("D4", RootDatum.Adjoint), ff3)
      val () = verifyGroupLaws ("D4(F2)", gD4F2, sampleRandoms (gD4F2, drawFinite ff2, 0w501, 6))
      val () = expectIntInf ("|D4(2)|", G.orderFinite (gD4F2, z2), zi 174182400)
      (* D4(3): even rank, center = Z/2 x Z/2 of order 4 for q=3! *)
      val () = expectIntInf ("|Spin_8^+(3)| / |POmega_8^+(3)| = 4",
        IntInf.quot (G.orderFinite (gD4F3SC, z3), G.orderFinite (gD4F3Adj, z3)), zi 4)

      val gF4F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("F4", RootDatum.Adjoint), ff2)
      val () = verifyGroupLaws ("F4(F2)", gF4F2, sampleRandoms (gF4F2, drawFinite ff2, 0w601, 5))
      (* |F4(2)| = 2^24*(2^2-1)*(2^6-1)*(2^8-1)*(2^12-1) = 3311126603366400 *)
      val () = expectIntInf ("|F4(2)|",
        G.orderFinite (gF4F2, z2),
        valOf (IntInf.fromString "3311126603366400"))

      (* E8(2) order & prime factorization cross-check *)
      val gE8F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("E8", RootDatum.Adjoint), ff2)
      val ordE8 = G.orderFinite (gE8F2, z2)
      val facE8 = G.factoredOrderFinite (gE8F2, z2)
      val () = expectIntInf ("|E8(2)| exact",
        ordE8,
        valOf (IntInf.fromString "337804753143634806261388190614085595079991692242467651576160959909068800000"))
      val () = expectIntInf ("factoredOrderFinite E8(2) multiplies back",
        FactorInt.factorBackList (facE8, NONE), ordE8)
    in
      ()
    end

  (* ---- 2. Twisted Steinberg, Suzuki, and Ree Groups ---- *)

  fun testTwistedGroups () =
    let
      val f2 = FF.init (z2, 1)
      val ff2 = FF.finiteFieldCtx f2
      val f4 = FF.init (z2, 2)
      val ff4 = FF.finiteFieldCtx f4
      val f8 = FF.init (z2, 3)
      val ff8 = FF.finiteFieldCtx f8
      val f3 = FF.init (z3, 1)
      val ff3 = FF.finiteFieldCtx f3
      val f9 = FF.init (z3, 2)
      val ff9 = FF.finiteFieldCtx f9
      val f27 = FF.init (z3, 3)
      val ff27 = FF.finiteFieldCtx f27

      (* 2A2(F4): |SU_3(2)| = 216 (SC), |PSU_3(2)| = 72 (Adjoint) *)
      val rd2A2SC = RootDatum.fromName bdg ("2A2", RootDatum.SC)
      val rd2A2Adj = RootDatum.fromName bdg ("2A2", RootDatum.Adjoint)
      val g2A2SC = G.overFiniteField bdg (rd2A2SC, ff4)
      val g2A2Adj = G.overFiniteField bdg (rd2A2Adj, ff4)
      val () = Expect.that ("2A2(F4) isTwisted", G.isTwisted g2A2SC andalso G.isTwisted g2A2Adj)
      val () = expectIntInf ("|SU_3(2)| = 216", G.orderFinite (g2A2SC, z2), zi 216)
      val () = expectIntInf ("|PSU_3(2)| = 72", G.orderFinite (g2A2Adj, z2), zi 72)
      val () = Expect.that ("2A2(F4) SC groupCtx orderOpt = SOME 216",
        #orderOpt (G.groupCtx bdg g2A2SC) = SOME (zi 216))
      val () = Expect.that ("2A2(F4) Adj groupCtx orderOpt = SOME 72",
        #orderOpt (G.groupCtx bdg g2A2Adj) = SOME (zi 72))
      val () = verifyGroupLaws ("2A2(F4) SC", g2A2SC, sampleRandoms (g2A2SC, drawFinite ff4, 0w701, 8))
      val () = verifyGroupLaws ("2A2(F4) Adj", g2A2Adj, sampleRandoms (g2A2Adj, drawFinite ff4, 0w702, 8))
      (* Exact BFS enumeration of ALL 216 elements of SU_3(2)!! *)
      val () = expectInt ("exact |SU_3(2)| = 216 via twisted Bruhat BFS",
        enumerateGroupOrder (g2A2SC, 300), 216)
      (* Verify twisted commutator in 2A2(F4): [x_0(1), x_0(z)] <> 1 *)
      val z4 = #primRoot ff4
      val c2A2 = G.chevalleyCommutator (g2A2SC, 0, FF.one f4, 0, z4)
      val () = Expect.that ("2A2(F4) twisted commutator [x_0(1), x_0(z)] non-empty", not (List.null c2A2))

      (* 2A2(F9): |SU_3(3)| = 6048 *)
      val g2A2F9 = G.overFiniteField bdg (rd2A2SC, ff9)
      val () = expectIntInf ("|SU_3(3)| = 6048", G.orderFinite (g2A2F9, z3), zi 6048)
      val () = verifyGroupLaws ("2A2(F9) SC", g2A2F9, sampleRandoms (g2A2F9, drawFinite ff9, 0w703, 8))
      val z9 = #primRoot ff9
      val x2A2a = G.rootSubgroupElt (g2A2F9, 0, FF.one f9)
      val x2A2b = G.rootSubgroupElt (g2A2F9, 0, z9)
      val comm2A2 = G.commutator bdg (g2A2F9, x2A2a, x2A2b)
      val fac2A2 = G.chevalleyCommutator (g2A2F9, 0, FF.one f9, 0, z9)
      val () = Expect.that ("2A2(F9) twisted commutator matches Bruhat commutator",
        #u1 (G.bruhatForm (g2A2F9, comm2A2)) = fac2A2 andalso not (List.null fac2A2))

      (* 2D4(F4) *)
      val g2D4F4 = G.overFiniteField bdg (RootDatum.fromName bdg ("2D4", RootDatum.Adjoint), ff4)
      val () = expectIntInf ("|2D4(2)| = 197406720", G.orderFinite (g2D4F4, z2), zi 197406720)
      val () = verifyGroupLaws ("2D4(F4)", g2D4F4, sampleRandoms (g2D4F4, drawFinite ff4, 0w704, 6))

      (* 3D4(F8): |3D4(2)| = 211341312 *)
      val g3D4F8 = G.overFiniteField bdg (RootDatum.fromName bdg ("3D4", RootDatum.Adjoint), ff8)
      val () = expectIntInf ("|3D4(2)| = 211341312", G.orderFinite (g3D4F8, z2), zi 211341312)
      val () = Expect.that ("3D4(F8) groupCtx orderOpt = SOME 211341312",
        #orderOpt (G.groupCtx bdg g3D4F8) = SOME (zi 211341312))
      val () = verifyGroupLaws ("3D4(F8)", g3D4F8, sampleRandoms (g3D4F8, drawFinite ff8, 0w705, 6))

      (* 2E6(F4): SC vs Adjoint divisor gcd(3, 2+1) = 3 *)
      val g2E6SC = G.overFiniteField bdg (RootDatum.fromName bdg ("2E6", RootDatum.SC), ff4)
      val g2E6Adj = G.overFiniteField bdg (RootDatum.fromName bdg ("2E6", RootDatum.Adjoint), ff4)
      val () = expectIntInf ("|2E6_SC(2)| / |2E6_Adj(2)| = 3",
        IntInf.quot (G.orderFinite (g2E6SC, z2), G.orderFinite (g2E6Adj, z2)), z3)
      val () = expectIntInf ("|2E6_Adj(2)| exact",
        G.orderFinite (g2E6Adj, z2),
        valOf (IntInf.fromString "76532479683774853939200"))

      (* Suzuki 2B2(F2) (order 20 via exact BFS!) and 2B2(F8) (|Sz(8)| = 29120!) *)
      val rd2B2SC = RootDatum.fromName bdg ("2B2", RootDatum.SC)
      val rd2B2Adj = RootDatum.fromName bdg ("2B2", RootDatum.Adjoint)
      val gSz2 = G.overFiniteField bdg (rd2B2Adj, ff2)
      val () = expectIntInf ("|Sz(2)| = 20", G.orderFinite (gSz2, z2), zi 20)
      val () = expectInt ("exact |Sz(2)| = 20 via Suzuki Bruhat BFS",
        enumerateGroupOrder (gSz2, 50), 20)

      val gSz8 = G.overFiniteField bdg (rd2B2SC, ff8)
      val () = expectIntInf ("|Sz(8)| = 29120", G.orderFinite (gSz8, zi 8), zi 29120)
      val () = Expect.that ("Sz(8) groupCtx orderOpt = SOME 29120",
        #orderOpt (G.groupCtx bdg gSz8) = SOME (zi 29120))
      val () = expectIntInf ("factoredOrderFinite Sz(8) round-trip",
        FactorInt.factorBackList (G.factoredOrderFinite (gSz8, zi 8), NONE), zi 29120)
      val () = verifyGroupLaws ("2B2(F8) Sz(8)", gSz8, sampleRandoms (gSz8, drawFinite ff8, 0w801, 8))
      (* Verify exact Suzuki multiplication law: [S(t, 0), S(u, 0)] = S(0, t*tau(u) + u*tau(t)) *)
      val z8 = #primRoot ff8
      val tau8 = fn x => FF.frobenius (f8, x, 2)
      val sT = G.rootSubgroupElt (gSz8, 1, FF.one f8)
      val sU = G.rootSubgroupElt (gSz8, 1, z8)
      val commSz = G.commutator bdg (gSz8, sT, sU)
      val expectedParam = FF.add (f8, FF.mul (f8, FF.one f8, tau8 z8), FF.mul (f8, z8, tau8 (FF.one f8)))
      val expectedSz = G.rootSubgroupElt (gSz8, 2, expectedParam)
      val () = Expect.that ("Sz(8) exact Suzuki commutator [S(1,0), S(z,0)] = S(0, tau(z)+z)",
        G.equal (gSz8, commSz, expectedSz))

      (* Ree 2G2(F3) and 2G2(F27): |2G2(27)| = 10073444472 *)
      val rd2G2 = RootDatum.fromName bdg ("2G2", RootDatum.Adjoint)
      val g2G2F3 = G.overFiniteField bdg (rd2G2, ff3)
      val g2G2F27 = G.overFiniteField bdg (rd2G2, ff27)
      val () = expectIntInf ("|2G2(3)| = 1512", G.orderFinite (g2G2F3, z3), zi 1512)
      val () = expectIntInf ("|2G2(27)| = 10073444472",
        G.orderFinite (g2G2F27, zi 27), valOf (IntInf.fromString "10073444472"))
      val () = Expect.that ("2G2(27) groupCtx orderOpt matches",
        #orderOpt (G.groupCtx bdg g2G2F27) = SOME (valOf (IntInf.fromString "10073444472")))
      val () = verifyGroupLaws ("2G2(F3)", g2G2F3, sampleRandoms (g2G2F3, drawFinite ff3, 0w901, 6))
      val () = verifyGroupLaws ("2G2(F27)", g2G2F27, sampleRandoms (g2G2F27, drawFinite ff27, 0w902, 8))
      val z27 = #primRoot ff27
      val c2G2 = G.chevalleyCommutator (g2G2F27, 0, FF.one f27, 0, z27)
      val () = Expect.that ("2G2(F27) twisted commutator non-trivial", not (List.null c2G2))

      (* Ree 2F4(F2): Tits group ambient order = 35942400 *)
      val g2F4F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("2F4", RootDatum.Adjoint), ff2)
      val () = expectIntInf ("|2F4(2)| = 35942400", G.orderFinite (g2F4F2, z2), zi 35942400)
      val () = expectIntInf ("factoredOrderFinite 2F4(2)",
        FactorInt.factorBackList (G.factoredOrderFinite (g2F4F2, z2), NONE), zi 35942400)
      val () = verifyGroupLaws ("2F4(F2)", g2F4F2, sampleRandoms (g2F4F2, drawFinite ff2, 0w1001, 5))

      (* Manual twisted constructor test (2A2 over F4 with explicit fieldAuto) *)
      val g2A2Manual = G.twisted bdg {
        datum = rd2A2SC,
        field = #field ff4,
        fieldAuto = fn x => FF.frobenius (f4, x, 1),
        autoOrder = 2
      }
      val () = Expect.that ("manual twisted 2A2(F4) works",
        G.isTwisted g2A2Manual andalso G.orderFinite (g2A2Manual, z2) = zi 216)
      val () = verifyGroupLaws ("manual 2A2(F4)", g2A2Manual,
        [G.rootSubgroupElt (g2A2Manual, 0, z4),
         G.weylElt (g2A2Manual, Vector.fromList [1, 2, 1]),
         G.torusElt (g2A2Manual, Vector.fromList [z4, FF.frobenius (f4, z4, 1)])])

      (* Verify ALL positive AND negative twisted root elements satisfy twist-invariance (via fromBruhat round-trip) *)
      fun verifyAllTwistedRoots (label : string, g : 'k G.t, scalar : 'k, skipFixed : bool) =
        let
          val rd = G.rootDatum g
          val nTot = RootDatum.numRoots rd
          fun lp idx =
            if idx >= nTot then ()
            else
              let
                val () =
                  let
                    val e = G.rootSubgroupElt (g, idx, scalar)
                    val rt = G.fromBruhat (g, G.bruhatForm (g, e))
                  in
                    Expect.that (label ^ ": root " ^ Int.toString idx ^ " fixed by twist", G.equal (g, rt, e))
                  end
                  handle E.Error {kind = E.Domain, ...} =>
                    if skipFixed then () else Expect.fail (label ^ ": unexpected Domain on root " ^ Int.toString idx)
              in
                lp (idx + 1)
              end
        in
          lp 0
        end
      val () = verifyAllTwistedRoots ("2A2(F4) all roots", g2A2SC, z4, true)
      val () = verifyAllTwistedRoots ("2A2(F9) all roots", g2A2F9, z9, true)
      val () = verifyAllTwistedRoots ("3D4(F8) all roots", g3D4F8, z8, true)
      val () = verifyAllTwistedRoots ("2B2(F8) all roots", gSz8, z8, false)
      val () = verifyAllTwistedRoots ("2G2(F27) all roots", g2G2F27, z27, false)
      val () = verifyAllTwistedRoots ("2F4(F2) all roots", g2F4F2, FF.one f2, false)

      (* Verify negative twisted commutator on 2B2(F8) against ambient split B2(F8) and twisted root element *)
      val gB2F8Split = G.overFiniteField bdg (RootDatum.fromName bdg ("B2", RootDatum.SC), ff8)
      val negCommSz = G.chevalleyCommutator (gSz8, 5, FF.one f8, 5, z8)
      val negCommSzAmbient =
        List.foldl (fn ({rootIdx, param}, acc) =>
          G.mul bdg (gB2F8Split, acc, G.rootSubgroupElt (gB2F8Split, rootIdx, param)))
          (G.identity gB2F8Split) negCommSz
      val negCommSzDirect =
        G.commutator bdg (gSz8, G.rootSubgroupElt (gSz8, 5, FF.one f8), G.rootSubgroupElt (gSz8, 5, z8))
      val negCommSzAsSplit = G.fromBruhat (gB2F8Split, G.bruhatForm (gSz8, negCommSzDirect))
      val () = Expect.that ("Sz(8) negative twisted commutator matches ambient split product",
        not (List.null negCommSz) andalso G.equal (gB2F8Split, negCommSzAsSplit, negCommSzAmbient))
      val () = Expect.that ("Sz(8) negative twisted commutator equals S_neg(0, tau(z)+z)",
        G.equal (gSz8, negCommSzDirect, G.rootSubgroupElt (gSz8, 6, expectedParam)))
    in
      ()
    end

  (* ---- 2b. Algebraic Extension Field Q(sqrt(2)): Split G2 & Twisted SU_3(Q(sqrt(2))/Q) ---- *)

  fun testAlgebraicExtensionField () =
    let
      (* Exact field Q(sqrt(2)) = {a + b*sqrt(2) : a, b in Q} with Galois conjugation a - b*sqrt(2) *)
      type q2 = Q.t * Q.t
      val q2Zero : q2 = (Q.zero, Q.zero)
      val q2One : q2 = (Q.one, Q.zero)
      fun q2Add ((a1, b1), (a2, b2)) = (Q.+ (a1, a2), Q.+ (b1, b2))
      fun q2Sub ((a1, b1), (a2, b2)) = (Q.- (a1, a2), Q.- (b1, b2))
      fun q2Neg (a, b) = (Q.~ a, Q.~ b)
      fun q2Mul ((a1, b1), (a2, b2)) =
        (Q.+ (Q.* (a1, a2), Q.* (Q.fromInt 2, Q.* (b1, b2))),
         Q.+ (Q.* (a1, b2), Q.* (b1, a2)))
      fun q2InvOpt (a, b) =
        let val norm = Q.- (Q.* (a, a), Q.* (Q.fromInt 2, Q.* (b, b))) in
          if Q.isZero norm then NONE
          else SOME (Q./ (a, norm), Q./ (Q.~ b, norm))
        end
      fun q2Inv x =
        case q2InvOpt x of
          SOME y => y
        | NONE => E.raiseError (E.DivByZero, "Q(sqrt(2))", "division by zero")
      fun q2Cmp ((a1, b1), (a2, b2)) =
        case Q.compare (a1, a2) of EQUAL => Q.compare (b1, b2) | ord => ord
      val q2Ring : q2 RC.ring_ctx = {
        name = "Q(sqrt(2))",
        isCommutative = true,
        characteristic = z0,
        zero = q2Zero,
        one = q2One,
        isZero = fn (a, b) => Q.isZero a andalso Q.isZero b,
        equal = fn (x, y) => x = y,
        compare = q2Cmp,
        toString = fn (a, b) => "(" ^ Q.toString a ^ "+" ^ Q.toString b ^ "*s2)",
        add = q2Add,
        sub = q2Sub,
        neg = q2Neg,
        mul = q2Mul,
        fromInt = fn k => (Q.fromIntInf k, Q.zero),
        invOpt = q2InvOpt
      }
      val q2Field : q2 RC.field_ctx = {
        ring = q2Ring,
        inv = q2Inv,
        divF = fn (x, y) => q2Mul (x, q2Inv y),
        fromRational = fn q => (q, Q.zero)
      }
      fun galoisConj (a, b) : q2 = (a, Q.~ b)
      fun drawQ2 rng =
        let
          val (a, rng1) = drawRat rng
          val (b, rng2) = drawRat rng1
        in
          ((a, b), rng2)
        end

      (* Split G2(Q(sqrt(2))) *)
      val gG2Q2 = G.fromName bdg ("G2", q2Field)
      val sG2Q2 = sampleRandoms (gG2Q2, drawQ2, 0w1501, 4)
      val () = verifyGroupLaws ("G2(Q(sqrt(2)))", gG2Q2, sG2Q2)

      (* Twisted SU_3(Q(sqrt(2))/Q) = 2A2 over Q(sqrt(2)) with Galois conjugation *)
      val gSU3Q2 = G.twisted bdg {
        datum = RootDatum.fromName bdg ("2A2", RootDatum.SC),
        field = q2Field,
        fieldAuto = galoisConj,
        autoOrder = 2
      }
      val sSU3Q2 = sampleRandoms (gSU3Q2, drawQ2, 0w1502, 5)
      val () = verifyGroupLaws ("2A2(Q(sqrt(2))) = SU_3(Q(sqrt(2))/Q)", gSU3Q2, sSU3Q2)
      val repSU3Q2 = G.standardRepresentation bdg gSU3Q2
      val () = expectInt ("SU_3(Q(sqrt(2))) standardRep degree = 3", GrpRep.degree repSU3Q2, 3)
      val () = Expect.that ("SU_3(Q(sqrt(2))) standardRep verifyHomOn",
        GrpRep.verifyHomOn (repSU3Q2, G.generators gSU3Q2 @ sSU3Q2))
    in
      ()
    end

  (* ---- 3. Representations: Standard, Adjoint, and Highest-Weight ---- *)

  fun testRepresentations () =
    let
      val f2 = FF.init (z2, 1)
      val ff2 = FF.finiteFieldCtx f2
      val f3 = FF.init (z3, 1)
      val ff3 = FF.finiteFieldCtx f3
      val f4 = FF.init (z2, 2)
      val ff4 = FF.finiteFieldCtx f4
      val f5 = FF.init (z5, 1)
      val ff5 = FF.finiteFieldCtx f5
      val f8 = FF.init (z2, 3)
      val ff8 = FF.finiteFieldCtx f8
      val f27 = FF.init (z3, 3)
      val ff27 = FF.finiteFieldCtx f27

      fun checkRep (label : string, g : 'k G.t, rep : ('k G.elt, 'k) GrpRep.t, expectedDeg : int, sample : 'k G.elt list) =
        let
          val allSample = G.identity g :: (G.generators g @ sample)
        in
          expectInt (label ^ " degree", GrpRep.degree rep, expectedDeg);
          Expect.that (label ^ " GrpRep.verifyHomOn", GrpRep.verifyHomOn (rep, allSample))
        end

      (* A2(F5) SC: 3D standard, 8D adjoint, 6D Sym^2 = V(2, 0) *)
      val gA2F5SC = G.overFiniteField bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), ff5)
      val sA2SC = sampleRandoms (gA2F5SC, drawFinite ff5, 0w2001, 5)
      val () = checkRep ("A2(F5) SC standard 3D", gA2F5SC, G.standardRepresentation bdg gA2F5SC, 3, sA2SC)
      val () = checkRep ("A2(F5) SC adjoint 8D", gA2F5SC, G.adjointRepresentation bdg gA2F5SC, 8, sA2SC)
      val () =
        case G.highestWeightRepresentation bdg (gA2F5SC, Vector.fromList [z2, z0]) of
          E.Decided rep6 => checkRep ("A2(F5) SC V(2,0) 6D", gA2F5SC, rep6, 6, sA2SC)
        | E.Undetermined {reason, ...} => Expect.fail ("A2(F5) V(2,0) undetermined: " ^ reason)

      (* A2(F5) Adjoint: 8D standard & 8D adjoint *)
      val gA2F5Adj = G.overFiniteField bdg (RootDatum.fromName bdg ("A2", RootDatum.Adjoint), ff5)
      val sA2Adj = sampleRandoms (gA2F5Adj, drawFinite ff5, 0w2002, 5)
      val () = checkRep ("A2(F5) Adj standard 8D", gA2F5Adj, G.standardRepresentation bdg gA2F5Adj, 8, sA2Adj)
      val () = checkRep ("A2(F5) Adj adjoint 8D", gA2F5Adj, G.adjointRepresentation bdg gA2F5Adj, 8, sA2Adj)

      (* B2(F3) Adjoint (5D standard, 10D adjoint) & SC (4D spin standard, 5D vector V(1,0), 10D adjoint) *)
      val gB2F3Adj = G.overFiniteField bdg (RootDatum.fromName bdg ("B2", RootDatum.Adjoint), ff3)
      val sB2Adj = sampleRandoms (gB2F3Adj, drawFinite ff3, 0w2003, 5)
      val () = checkRep ("B2(F3) Adj standard 5D", gB2F3Adj, G.standardRepresentation bdg gB2F3Adj, 5, sB2Adj)
      val () = checkRep ("B2(F3) Adj adjoint 10D", gB2F3Adj, G.adjointRepresentation bdg gB2F3Adj, 10, sB2Adj)

      val gB2F3SC = G.overFiniteField bdg (RootDatum.fromName bdg ("B2", RootDatum.SC), ff3)
      val sB2SC = sampleRandoms (gB2F3SC, drawFinite ff3, 0w2004, 5)
      val () = checkRep ("B2(F3) SC standard 4D", gB2F3SC, G.standardRepresentation bdg gB2F3SC, 4, sB2SC)
      val () = checkRep ("B2(F3) SC adjoint 10D", gB2F3SC, G.adjointRepresentation bdg gB2F3SC, 10, sB2SC)
      val () =
        case G.highestWeightRepresentation bdg (gB2F3SC, Vector.fromList [z1, z0]) of
          E.Decided rep5 => checkRep ("B2(F3) SC V(1,0) 5D", gB2F3SC, rep5, 5, sB2SC)
        | E.Undetermined {reason, ...} => Expect.fail ("B2(F3) V(1,0) undetermined: " ^ reason)

      (* G2(F3): 7D standard rep & 14D adjoint rep in char 3 (critical Kostant Z-lattice divided-power test!) *)
      val gG2F3 = G.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), ff3)
      val sG2F3 = sampleRandoms (gG2F3, drawFinite ff3, 0w2005, 5)
      val () = checkRep ("G2(F3) standard 7D", gG2F3, G.standardRepresentation bdg gG2F3, 7, sG2F3)
      val () = checkRep ("G2(F3) adjoint 14D", gG2F3, G.adjointRepresentation bdg gG2F3, 14, sG2F3)

      (* G2(F2): 7D standard rep & 14D adjoint rep in char 2 *)
      val gG2F2 = G.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), ff2)
      val sG2F2 = sampleRandoms (gG2F2, drawFinite ff2, 0w2006, 5)
      val () = checkRep ("G2(F2) standard 7D", gG2F2, G.standardRepresentation bdg gG2F2, 7, sG2F2)
      val () = checkRep ("G2(F2) adjoint 14D", gG2F2, G.adjointRepresentation bdg gG2F2, 14, sG2F2)

      (* D4(F2) SC: 8D natural representation *)
      val gD4F2SC = G.overFiniteField bdg (RootDatum.fromName bdg ("D4", RootDatum.SC), ff2)
      val sD4F2 = sampleRandoms (gD4F2SC, drawFinite ff2, 0w2010, 4)
      val () = checkRep ("D4(F2) SC standard 8D", gD4F2SC, G.standardRepresentation bdg gD4F2SC, 8, sD4F2)

      (* GL_3(F5) via standard e_i - e_{i+1} root datum: faithful 3D standard rep *)
      val matGL3 = IntMat.fromRows (Vector.fromList [
        Vector.fromList [z1, zi ~1, z0],
        Vector.fromList [z0, z1, zi ~1]
      ])
      val rdGL3Std = RootDatum.fromRootsAndCoroots bdg {simpleRoots = matGL3, simpleCoroots = matGL3}
      val gGL3Std = G.overFiniteField bdg (rdGL3Std, ff5)
      val sGL3Std = sampleRandoms (gGL3Std, drawFinite ff5, 0w2011, 5)
      val repGL3Std = G.standardRepresentation bdg gGL3Std
      val () = checkRep ("GL_3(F5) standard 3D", gGL3Std, repGL3Std, 3, sGL3Std)
      val () = Expect.that ("GL_3(F5) standard 3D faithful on sample",
        GrpRep.isFaithfulOn (repGL3Std, Vector.fromList (G.identity gGL3Std :: sGL3Std)))

      (* Twisted group representations: 2A2(F4) SC (3D), 2B2(F8) SC (4D), 2G2(F27) (7D & 14D) *)
      val g2A2SC = G.overFiniteField bdg (RootDatum.fromName bdg ("2A2", RootDatum.SC), ff4)
      val s2A2 = sampleRandoms (g2A2SC, drawFinite ff4, 0w2007, 4)
      val () = checkRep ("2A2(F4) SC standard 3D", g2A2SC, G.standardRepresentation bdg g2A2SC, 3, s2A2)

      val gSz8SC = G.overFiniteField bdg (RootDatum.fromName bdg ("2B2", RootDatum.SC), ff8)
      val sSz8 = sampleRandoms (gSz8SC, drawFinite ff8, 0w2008, 4)
      val () = checkRep ("2B2(F8) SC standard 4D", gSz8SC, G.standardRepresentation bdg gSz8SC, 4, sSz8)

      val g2G2F27 = G.overFiniteField bdg (RootDatum.fromName bdg ("2G2", RootDatum.Adjoint), ff27)
      val s2G2 = sampleRandoms (g2G2F27, drawFinite ff27, 0w2009, 4)
      val () = checkRep ("2G2(F27) standard 7D", g2G2F27, G.standardRepresentation bdg g2G2F27, 7, s2G2)
      val () = checkRep ("2G2(F27) adjoint 14D", g2G2F27, G.adjointRepresentation bdg g2G2F27, 14, s2G2)

      (* Budget exhaustion returns Undetermined cleanly *)
      val tinyBdg = {
        math = MathBudget.strict16MiB,
        maxLieDim = 512,
        maxRoots = 2048,
        maxWeylOrder = 4096,
        maxPbwDegree = 16,
        maxWeightDim = 5,
        maxKlLength = 24,
        maxKmHeight = 32
      }
      val () =
        case G.highestWeightRepresentation tinyBdg (gG2F3, Vector.fromList [z1, z0]) of
          E.Undetermined _ => Expect.that ("tight maxWeightDim returns Undetermined for 7D G2 rep", true)
        | E.Decided _ => Expect.fail "expected Undetermined for maxWeightDim=5 on 7D G2 rep"
    in
      ()
    end

  (* ---- 4. Morphisms: algebraicHom, frobeniusMap, graphAutomorphism ---- *)

  fun testMorphisms () =
    let
      val f2 = FF.init (z2, 1)
      val ff2 = FF.finiteFieldCtx f2
      val f4 = FF.init (z2, 2)
      val ff4 = FF.finiteFieldCtx f4
      val f3 = FF.init (z3, 1)
      val ff3 = FF.finiteFieldCtx f3
      val f5 = FF.init (z5, 1)
      val ff5 = FF.finiteFieldCtx f5

      (* algebraicHom: A2(F2) -> A2(F4) via FiniteField.embed *)
      val rdA2SC = RootDatum.fromName bdg ("A2", RootDatum.SC)
      val gA2F2 = G.overFiniteField bdg (rdA2SC, ff2)
      val gA2F4 = G.overFiniteField bdg (rdA2SC, ff4)
      val emb = FF.embed (f2, f4)
      val algH = G.algebraicHom (gA2F2, gA2F4, fn x => FF.applyMap (emb, x))
      val sA2F2 = sampleRandoms (gA2F2, drawFinite ff2, 0w3001, 6)
      val () =
        List.app (fn a =>
          List.app (fn b =>
            let
              val lhs = MM.applyHom (algH, G.mul bdg (gA2F2, a, b))
              val rhs = G.mul bdg (gA2F4, MM.applyHom (algH, a), MM.applyHom (algH, b))
            in
              Expect.that ("algebraicHom A2(F2)->A2(F4) preserves mul", G.equal (gA2F4, lhs, rhs))
            end) sA2F2) sA2F2

      (* frobeniusMap on A2(F4): order 2 homomorphism *)
      val frobH = G.frobeniusMap (gA2F4, fn x => FF.frobenius (f4, x, 1))
      val sA2F4 = sampleRandoms (gA2F4, drawFinite ff4, 0w3002, 6)
      val () =
        List.app (fn a =>
          let
            val fa = MM.applyHom (frobH, a)
            val ffa = MM.applyHom (frobH, fa)
          in
            Expect.that ("frobeniusMap on A2(F4) has order 2", G.equal (gA2F4, ffa, a));
            List.app (fn b =>
              let
                val lhs = MM.applyHom (frobH, G.mul bdg (gA2F4, a, b))
                val rhs = G.mul bdg (gA2F4, fa, MM.applyHom (frobH, b))
              in
                Expect.that ("frobeniusMap preserves mul", G.equal (gA2F4, lhs, rhs))
              end) sA2F4
          end) sA2F4

      (* graphAutomorphism on A2(F5) with (1 2) *)
      val gA2F5 = G.overFiniteField bdg (rdA2SC, ff5)
      val pSwap = Perm.fromImages (Vector.fromList [2, 1])
      val gAutoA2 = G.graphAutomorphism (gA2F5, pSwap)
      val sA2F5 = sampleRandoms (gA2F5, drawFinite ff5, 0w3003, 6)
      val () =
        List.app (fn a =>
          let
            val ga = MM.applyHom (gAutoA2, a)
            val gga = MM.applyHom (gAutoA2, ga)
            val pre = MM.preimageHom (gAutoA2, ga)
          in
            Expect.that ("graphAutomorphism A2 has order 2", G.equal (gA2F5, gga, a));
            Expect.that ("graphAutomorphism A2 preimage round-trips",
              case pre of SOME p => G.equal (gA2F5, p, a) | NONE => false);
            List.app (fn b =>
              let
                val lhs = MM.applyHom (gAutoA2, G.mul bdg (gA2F5, a, b))
                val rhs = G.mul bdg (gA2F5, ga, MM.applyHom (gAutoA2, b))
              in
                Expect.that ("graphAutomorphism A2 preserves mul", G.equal (gA2F5, lhs, rhs))
              end) sA2F5
          end) sA2F5

      (* graphAutomorphism triality (1 3 4) on D4(F3) SC *)
      val gD4F3 = G.overFiniteField bdg (RootDatum.fromName bdg ("D4", RootDatum.SC), ff3)
      val pTri = Perm.fromImages (Vector.fromList [3, 2, 4, 1])
      val gAutoD4 = G.graphAutomorphism (gD4F3, pTri)
      val sD4 = sampleRandoms (gD4F3, drawFinite ff3, 0w3004, 5)
      val () =
        List.app (fn a =>
          let
            val g1 = MM.applyHom (gAutoD4, a)
            val g2 = MM.applyHom (gAutoD4, g1)
            val g3 = MM.applyHom (gAutoD4, g2)
          in
            Expect.that ("D4 triality graphAutomorphism has order 3", G.equal (gD4F3, g3, a));
            List.app (fn b =>
              let
                val lhs = MM.applyHom (gAutoD4, G.mul bdg (gD4F3, a, b))
                val rhs = G.mul bdg (gD4F3, g1, MM.applyHom (gAutoD4, b))
              in
                Expect.that ("D4 triality preserves mul", G.equal (gD4F3, lhs, rhs))
              end) sD4
          end) sD4
    in
      ()
    end

  (* ---- 5. Toral, Extended (GL_n), Error & Domain Validation ---- *)

  fun testEdgeCasesAndErrors () =
    let
      val f2 = FF.init (z2, 1)
      val ff2 = FF.finiteFieldCtx f2
      val f3 = FF.init (z3, 1)
      val ff3 = FF.finiteFieldCtx f3
      val f4 = FF.init (z2, 2)
      val ff4 = FF.finiteFieldCtx f4
      val f5 = FF.init (z5, 1)
      val ff5 = FF.finiteFieldCtx f5

      (* Pure toral group T_2(F5): abelian, order (5-1)^2 = 16 *)
      val gT2 = G.overFiniteField bdg (RootDatum.toral 2, ff5)
      val () = expectInt ("T_2 rank = 0", G.rank gT2, 0)
      val () = expectIntInf ("|T_2(F5)| = 16", G.orderFinite (gT2, z5), zi 16)
      val () = Expect.that ("T_2 groupCtx isAbelian", #isAbelian (G.groupCtx bdg gT2))
      val () = verifyGroupLaws ("T_2(F5)", gT2, sampleRandoms (gT2, drawFinite ff5, 0w4001, 5))
      val repT2 = G.standardRepresentation bdg gT2
      val () = expectInt ("T_2 standardRep deg = 2", GrpRep.degree repT2, 2)
      val () = Expect.that ("T_2 standardRep verifyHomOn",
        GrpRep.verifyHomOn (repT2, sampleRandoms (gT2, drawFinite ff5, 0w4002, 5)))

      (* Extended root datum GL_3 = extended(A2_SC, 1) over F5 *)
      val rdGL3 = RootDatum.extended bdg (RootDatum.fromName bdg ("A2", RootDatum.SC), 1)
      val gGL3 = G.overFiniteField bdg (rdGL3, ff5)
      val () = expectIntInf ("|GL_3(5)| = 4 * 372000 = 1488000",
        G.orderFinite (gGL3, z5), zi 1488000)
      val () = verifyGroupLaws ("GL_3(F5)", gGL3, sampleRandoms (gGL3, drawFinite ff5, 0w4003, 5))
      val () = Expect.that ("toString identity = \"1\"", G.toString (gGL3, G.identity gGL3) = "1")

      (* CustomIsogeny SO_8^+(3) (intermediate sublattice of index 2 in P(D4)) *)
      val matSO8 = IntMat.fromRows (Vector.fromList [
        Vector.fromList [z1, z0, z0, z0],
        Vector.fromList [z0, z1, z0, z0],
        Vector.fromList [z0, z0, z1, z1],
        Vector.fromList [z0, z0, z0, z2]
      ])
      val rdSO8 = RootDatum.fromName bdg ("D4", RootDatum.CustomIsogeny matSO8)
      val gSO8 = G.overFiniteField bdg (rdSO8, ff3)
      val gSpin8 = G.overFiniteField bdg (RootDatum.fromName bdg ("D4", RootDatum.SC), ff3)
      val () = expectIntInf ("|Spin_8^+(3)| / |SO_8^+(3)| = 2",
        IntInf.quot (G.orderFinite (gSpin8, z3), G.orderFinite (gSO8, z3)), z2)
      val () = verifyGroupLaws ("SO_8^+(F3) CustomIsogeny", gSO8, sampleRandoms (gSO8, drawFinite ff3, 0w4004, 4))

      (* Domain / error checks *)
      val rd2A2 = RootDatum.fromName bdg ("2A2", RootDatum.SC)
      val rdA2 = RootDatum.fromName bdg ("A2", RootDatum.SC)
      val rdA2Adj = RootDatum.fromName bdg ("A2", RootDatum.Adjoint)
      val rdB2 = RootDatum.fromName bdg ("B2", RootDatum.Adjoint)
      val rd2B2 = RootDatum.fromName bdg ("2B2", RootDatum.Adjoint)
      val rd2G2 = RootDatum.fromName bdg ("2G2", RootDatum.Adjoint)
      val gA2 = G.overFiniteField bdg (rdA2, ff5)
      val gA2Adj = G.overFiniteField bdg (rdA2Adj, ff5)
      val gB2 = G.overFiniteField bdg (rdB2, ff3)
      val g2B2 = G.overFiniteField bdg (rd2B2, ff2)
      val g2G2 = G.overFiniteField bdg (rd2G2, ff3)

      val () = expectMathError ("make rejects twisted datum", E.Domain,
        fn () => G.make bdg (rd2A2, #field ff4))
      val () = expectMathError ("twisted rejects split datum", E.Domain,
        fn () => G.twisted bdg {datum = rdA2, field = #field ff4, fieldAuto = fn x => x, autoOrder = 2})
      val () = expectMathError ("twisted rejects wrong autoOrder", E.Domain,
        fn () => G.twisted bdg {datum = rd2A2, field = #field ff4, fieldAuto = fn x => x, autoOrder = 3})
      val () = expectMathError ("overFiniteField rejects odd deg for 2A2", E.Domain,
        fn () => G.overFiniteField bdg (rd2A2, ff2))
      val () = expectMathError ("overFiniteField rejects even deg for 2B2", E.Domain,
        fn () => G.overFiniteField bdg (rd2B2, ff4))
      val () = expectMathError ("overFiniteField rejects char 3 for 2B2", E.Domain,
        fn () => G.overFiniteField bdg (rd2B2, ff3))
      val () = expectMathError ("orderFinite rejects q < 2", E.Domain,
        fn () => G.orderFinite (gA2, z1))
      val () = expectMathError ("orderFinite rejects q = 4 for 2B2", E.Domain,
        fn () => G.orderFinite (g2B2, zi 4))
      val () = expectMathError ("orderFinite rejects q = 9 for 2G2", E.Domain,
        fn () => G.orderFinite (g2G2, zi 9))
      val () = expectMathError ("rootSubgroupElt rejects out of range", E.Domain,
        fn () => G.rootSubgroupElt (gA2, 99, FF.one f5))
      val () = expectMathError ("torusElt rejects zero entry", E.DivByZero,
        fn () => G.torusElt (gA2, Vector.fromList [FF.zero f5, FF.one f5]))
      val () = expectMathError ("torusElt rejects wrong length", E.DimensionMismatch,
        fn () => G.torusElt (gA2, Vector.fromList [FF.one f5]))
      val () = expectMathError ("weylElt rejects out of range", E.Domain,
        fn () => G.weylElt (gA2, Vector.fromList [3]))
      val () = expectMathError ("chevalleyCommutator rejects opposite roots", E.Domain,
        fn () => G.chevalleyCommutator (gA2, 0, FF.one f5, 3, FF.one f5))
      val () = expectMathError ("highestWeightRepresentation rejects non-dominant weight", E.Domain,
        fn () => G.highestWeightRepresentation bdg (gA2, Vector.fromList [zi ~1, z1]))
      val () = expectMathError ("highestWeightRepresentation rejects weight outside X (omega_1 on PGL_3)", E.Domain,
        fn () => G.highestWeightRepresentation bdg (gA2Adj, Vector.fromList [z1, z0]))
      val () = expectMathError ("algebraicHom rejects incompatible root data", E.Domain,
        fn () => G.algebraicHom (gA2, gB2, fn _ => FF.one f3))
      val () = expectMathError ("graphAutomorphism rejects non-automorphism on B2", E.Domain,
        fn () => G.graphAutomorphism (gB2, Perm.fromImages (Vector.fromList [2, 1])))
      val () = expectMathError ("make rejects non-reduced BC2", E.Domain,
        fn () => G.make bdg (RootDatum.nonReducedBC bdg (2, RootDatum.Adjoint), RC.ratFieldCtx))
    in
      ()
    end

  val tests =
    Test.describe "math/lie/group_of_lie_type"
      [Test.it "split-chevalley-groups" testSplitChevalleyGroups,
       Test.it "twisted-steinberg-suzuki-ree" testTwistedGroups,
       Test.it "algebraic-extension-q-sqrt2" testAlgebraicExtensionField,
       Test.it "representations-standard-adjoint-hw" testRepresentations,
       Test.it "morphisms-alg-frob-graph" testMorphisms,
       Test.it "edge-cases-toral-gln-errors" testEdgeCasesAndErrors]
end

structure GroupOfLieTypeTestMain =
  Main (struct val name = "math/lie/group_of_lie_type" val tests = GroupOfLieTypeTest.tests end)
val () = GroupOfLieTypeTestMain.main ()
