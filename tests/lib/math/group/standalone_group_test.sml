(* libraries: collections random rational logic/rewrite math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Standalone mathematical self-verifier for Pillar 1 core modules:
   PcCollector (H70), FreeGroup (H78), BraidGroup (H82), and RwsMonoid (H87). *)

structure StandaloneGroupTest =
struct
  type counters = int array

  fun check (c : counters) (name : string, cond : bool) : unit =
    (Array.update (c, 0, Array.sub (c, 0) + 1);
     if cond then Array.update (c, 1, Array.sub (c, 1) + 1)
     else
       raise Fail ("FAIL: " ^ name))

  fun checkRaisesWith (c : counters) (name : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (Array.update (c, 0, Array.sub (c, 0) + 1);
     let
       val got =
         (ignore (f ()); NONE)
         handle MathError.Error {kind, ...} => SOME kind
     in
       case got of
         SOME k =>
           if k = expected then Array.update (c, 1, Array.sub (c, 1) + 1)
           else
             raise Fail
               ("FAIL: " ^ name ^ " raised " ^ MathError.kindToString k
                ^ ", expected " ^ MathError.kindToString expected)
       | NONE =>
           raise Fail
             ("FAIL: " ^ name ^ " did not raise expected "
              ^ MathError.kindToString expected)
     end)

  val defaultBudget : PcCollector.budget = {
    math = MathBudget.default,
    maxCosets = 10000,
    maxBacktrackNodes = 4096,
    maxRewriteRules = 256,
    maxFsaStates = 4096,
    maxSubgroups = 512,
    maxCompTreeDepth = 32
  }

  fun vec (xs : int list) : int vector = Vector.fromList xs

  fun inf (n : int) : IntInf.int = IntInf.fromInt n

  (* =====================================================================
     1. PcCollector (H70) tests
     ===================================================================== *)

  fun allExpVecs (relOrders : int vector) : int vector list =
    let
      val n = Vector.length relOrders
      fun go i =
        if i >= n then [[]]
        else
          let
            val pi = Vector.sub (relOrders, i)
            val tails = go (i + 1)
            fun addE e =
              if e >= pi then []
              else List.map (fn t => e :: t) tails @ addE (e + 1)
          in
            addE 0
          end
    in
      List.map Vector.fromList (go 0)
    end

  fun verifyFinitePcGroup (c : counters) (tag : string, col : PcCollector.t, expectedOrder : int) : unit =
    let
      val check = check c
      val bdg = defaultBudget
      val () = check (tag ^ ": isConsistent", PcCollector.isConsistent bdg col)
      val () = check (tag ^ ": order", PcCollector.order col = inf expectedOrder)
      val id = PcCollector.identity col
      val elts = allExpVecs (PcCollector.relOrders col)
      val () = check (tag ^ ": element count", List.length elts = expectedOrder)
      (* Verify inverse and elemOrder for every element *)
      val () =
        List.app (fn x =>
          let
            val xi = PcCollector.inv bdg (col, x)
            val ord = PcCollector.elemOrder bdg (col, x)
          in
            check (tag ^ ": x * x^-1 = 1", PcCollector.mul bdg (col, x, xi) = id);
            check (tag ^ ": x^-1 * x = 1", PcCollector.mul bdg (col, xi, x) = id);
            check (tag ^ ": x^ord = 1", PcCollector.pow bdg (col, x, ord) = id);
            check (tag ^ ": x^(-ord) = 1", PcCollector.pow bdg (col, x, IntInf.~ ord) = id);
            if ord > inf 1 then
              check (tag ^ ": x^(ord-1) = x^-1",
                     PcCollector.pow bdg (col, x, IntInf.- (ord, inf 1)) = xi)
            else ()
          end) elts
    in
      ()
    end

  fun testPcCollector (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x
      val verifyFinitePcGroup = verifyFinitePcGroup c
      val bdg = defaultBudget

      (* Trivial group (n = 0) *)
      val triv = PcCollector.init {
        relOrders = vec [],
        powers = Vector.fromList [],
        conjugates = []
      }
      val () = verifyFinitePcGroup ("PC trivial", triv, 1)
      val () = check ("PC trivial depth", PcCollector.depth (PcCollector.identity triv) = 0)
      val () = check ("PC trivial leadingExp", PcCollector.leadingExp (PcCollector.identity triv) = 0)

      (* S_3: g0^2 = 1, g1^3 = 1, g1^g0 = g1^2 *)
      val s3 = PcCollector.init {
        relOrders = vec [2, 3],
        powers = Vector.fromList [[], []],
        conjugates = [(1, 0, [(1, 2)])]
      }
      val () = verifyFinitePcGroup ("PC S_3", s3, 6)
      (* Also test negative exponent in conjugate RHS: g1^g0 = g1^-1 *)
      val s3Neg = PcCollector.init {
        relOrders = vec [2, 3],
        powers = Vector.fromList [[], []],
        conjugates = [(1, 0, [(1, ~1)])]
      }
      val () = verifyFinitePcGroup ("PC S_3 neg conj", s3Neg, 6)
      val g0 = PcCollector.generator (s3, 0)
      val g1 = PcCollector.generator (s3, 1)
      val () = check ("PC S_3 conj", PcCollector.conjugate bdg (s3, g1, g0) = vec [0, 2])
      val () = check ("PC S_3 comm", PcCollector.commutator bdg (s3, g1, g0) = vec [0, 1])
      val () = check ("PC S_3 collectWord neg",
                      PcCollector.collectWord bdg (s3, [(1, ~1), (0, ~1)])
                      = PcCollector.mul bdg (s3, PcCollector.inv bdg (s3, g1), PcCollector.inv bdg (s3, g0)))

      (* A_4: g0^3 = 1, g1^2 = 1, g2^2 = 1, g1^g0 = g2, g2^g0 = g1*g2, g2^g1 = g2 *)
      val a4 = PcCollector.init {
        relOrders = vec [3, 2, 2],
        powers = Vector.fromList [[], [], []],
        conjugates = [(1, 0, [(2, 1)]), (2, 0, [(1, 1), (2, 1)])]
      }
      val () = verifyFinitePcGroup ("PC A_4", a4, 12)
      val a4Orders =
        ListSort.sort IntInf.compare
          (List.map (fn x => PcCollector.elemOrder bdg (a4, x))
            (allExpVecs (PcCollector.relOrders a4)))
      val () = check ("PC A_4 order profile",
                      a4Orders = List.map inf [1, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3])

      (* D_8: g0^2 = 1 (s), g1^2 = g2 (r), g2^2 = 1 (r^2), g1^g0 = g1*g2 *)
      val d8 = PcCollector.init {
        relOrders = vec [2, 2, 2],
        powers = Vector.fromList [[], [(2, 1)], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)])]
      }
      val () = verifyFinitePcGroup ("PC D_8", d8, 8)
      val d8Orders =
        ListSort.sort IntInf.compare
          (List.map (fn x => PcCollector.elemOrder bdg (d8, x))
            (allExpVecs (PcCollector.relOrders d8)))
      val () = check ("PC D_8 order profile",
                      d8Orders = List.map inf [1, 2, 2, 2, 2, 2, 4, 4])

      (* Q_8: g0^2 = g2, g1^2 = g2, g2^2 = 1, g1^g0 = g1*g2 *)
      val q8 = PcCollector.init {
        relOrders = vec [2, 2, 2],
        powers = Vector.fromList [[(2, 1)], [(2, 1)], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)])]
      }
      val () = verifyFinitePcGroup ("PC Q_8", q8, 8)
      val q8Orders =
        ListSort.sort IntInf.compare
          (List.map (fn x => PcCollector.elemOrder bdg (q8, x))
            (allExpVecs (PcCollector.relOrders q8)))
      val () = check ("PC Q_8 order profile",
                      q8Orders = List.map inf [1, 2, 4, 4, 4, 4, 4, 4])
      val qi = PcCollector.generator (q8, 0)
      val qj = PcCollector.generator (q8, 1)
      val qk = PcCollector.mul bdg (q8, qi, qj)
      val qm1 = PcCollector.generator (q8, 2)
      val () = check ("PC Q_8 k^2 = -1", PcCollector.mul bdg (q8, qk, qk) = qm1)
      val () = check ("PC Q_8 depth/leadingExp",
                      PcCollector.depth qm1 = 2 andalso PcCollector.leadingExp qm1 = 1)

      (* Heisenberg mod p: extraspecial p^{1+2}_+ for p = 3 and p = 5 *)
      fun makeHeisenberg p =
        PcCollector.init {
          relOrders = vec [p, p, p],
          powers = Vector.fromList [[], [], []],
          conjugates = [(1, 0, [(1, 1), (2, 1)])]
        }
      val heis3 = makeHeisenberg 3
      val () = verifyFinitePcGroup ("PC 3^{1+2}_+", heis3, 27)
      val () = check ("PC 3^{1+2}_+ exponent 3",
                      List.all (fn x =>
                        PcCollector.elemOrder bdg (heis3, x) = inf 1
                        orelse PcCollector.elemOrder bdg (heis3, x) = inf 3)
                        (allExpVecs (PcCollector.relOrders heis3)))

      val heis5 = makeHeisenberg 5
      val () = check ("PC Heis(5) consistent", PcCollector.isConsistent bdg heis5)
      val () = check ("PC Heis(5) order", PcCollector.order heis5 = inf 125)
      val h5x = PcCollector.generator (heis5, 0)
      val h5y = PcCollector.generator (heis5, 1)
      val h5z = PcCollector.generator (heis5, 2)
      val () = check ("PC Heis(5) [y, x] = z",
                      PcCollector.commutator bdg (heis5, h5y, h5x) = h5z)
      val () = check ("PC Heis(5) ord(x*y) = 5",
                      PcCollector.elemOrder bdg (heis5, PcCollector.mul bdg (heis5, h5x, h5y)) = inf 5)

      (* Extraspecial 3^{1+2}_- (exponent 9): g0^3 = g2, g1^3 = 1, g2^3 = 1, g1^g0 = g1*g2 *)
      val extra3m = PcCollector.init {
        relOrders = vec [3, 3, 3],
        powers = Vector.fromList [[(2, 1)], [], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)])]
      }
      val () = verifyFinitePcGroup ("PC 3^{1+2}_-", extra3m, 27)
      val () = check ("PC 3^{1+2}_- ord(g0) = 9",
                      PcCollector.elemOrder bdg (extra3m, PcCollector.generator (extra3m, 0)) = inf 9)

      (* Composite relative orders: D_12 = <s, r | s^2 = 1, r^6 = 1, r^s = r^5> *)
      val d12 = PcCollector.init {
        relOrders = vec [2, 6],
        powers = Vector.fromList [[], []],
        conjugates = [(1, 0, [(1, 5)])]
      }
      val () = verifyFinitePcGroup ("PC D_12 composite", d12, 12)
      val () = check ("PC D_12 ord(r) = 6",
                      PcCollector.elemOrder bdg (d12, PcCollector.generator (d12, 1)) = inf 6)
      val () = check ("PC D_12 ord(r^2) = 3",
                      PcCollector.elemOrder bdg (d12, vec [0, 2]) = inf 3)
      val () = check ("PC D_12 ord(s*r) = 2",
                      PcCollector.elemOrder bdg (d12, vec [1, 1]) = inf 2)

      (* Inconsistent PC presentations MUST be rejected *)
      (* Fails Test 3: g1 (g0^3) <> (g1 g0) g0^2 *)
      val bad3 = PcCollector.init {
        relOrders = vec [3, 3],
        powers = Vector.fromList [[], []],
        conjugates = [(1, 0, [(1, 2)])]
      }
      val () = check ("PC bad3 inconsistent", not (PcCollector.isConsistent bdg bad3))

      (* Fails Test 4: (g0^2) g0 <> g0 (g0^2) *)
      val bad4 = PcCollector.init {
        relOrders = vec [2, 2, 2],
        powers = Vector.fromList [[(1, 1)], [], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)])]
      }
      val () = check ("PC bad4 inconsistent", not (PcCollector.isConsistent bdg bad4))

      (* Fails Test 2: (g1^2) g0 <> g1 (g1 g0) *)
      val bad2 = PcCollector.init {
        relOrders = vec [2, 2, 2],
        powers = Vector.fromList [[], [(2, 1)], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)]), (2, 0, [])]
      }
      val () = check ("PC bad2 inconsistent", not (PcCollector.isConsistent bdg bad2))

      (* Fails Test 1 ONLY: (g3 g1) g0 <> g3 (g1 g0) while all pair/power checks pass *)
      val bad1 = PcCollector.init {
        relOrders = vec [2, 2, 2, 2, 2],
        powers = Vector.fromList [[], [], [], [], []],
        conjugates = [(1, 0, [(1, 1), (2, 1)]), (3, 2, [(3, 1), (4, 1)])]
      }
      val () = check ("PC bad1 (triple assoc) inconsistent", not (PcCollector.isConsistent bdg bad1))

      (* Domain errors *)
      val () =
        checkRaisesKind ("PC init relOrder < 2", MathError.Domain, fn () =>
          PcCollector.init {relOrders = vec [1], powers = Vector.fromList [[]], conjugates = []})
      val () =
        checkRaisesKind ("PC init non-upper power", MathError.Domain, fn () =>
          PcCollector.init {relOrders = vec [2, 2], powers = Vector.fromList [[(0, 1)], []], conjugates = []})
      val () =
        checkRaisesKind ("PC init non-upper conj", MathError.Domain, fn () =>
          PcCollector.init {relOrders = vec [2, 2], powers = Vector.fromList [[], []], conjugates = [(1, 0, [(0, 1)])]})

      (* Budget error *)
      val tinyBdg : PcCollector.budget = {
        math = {
          maxBits = 64, maxDegree = 8, maxMatrixDim = 8,
          maxSeriesTerms = 8, maxIters = 1, maxFactorWork = 8, maxDataBytes = 64
        },
        maxCosets = 10, maxBacktrackNodes = 10, maxRewriteRules = 10,
        maxFsaStates = 10, maxSubgroups = 10, maxCompTreeDepth = 4
      }
      val () =
        checkRaisesKind ("PC budget overflow", MathError.Budget, fn () =>
          PcCollector.collectWord tinyBdg (heis5, [(1, 4), (0, 4), (1, 3), (0, 3)]))
    in
      ()
    end

  (* =====================================================================
     2. FreeGroup (H78) tests
     ===================================================================== *)

  fun testFreeGroup (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x
      val bdg = defaultBudget
      val f0 = FreeGroup.make 0
      val f2 = FreeGroup.make 2
      val f3 = FreeGroup.makeNamed ["a", "b", "c"]
      val () = check ("FG rank", FreeGroup.rank f0 = 0 andalso FreeGroup.rank f2 = 2 andalso FreeGroup.rank f3 = 3)
      val () = check ("FG names", FreeGroup.generatorNames f3 = Vector.fromList ["a", "b", "c"])

      val id2 = FreeGroup.identity f2
      val x1 = FreeGroup.generator (f2, 1)
      val x2 = FreeGroup.generator (f2, 2)
      val x1i = FreeGroup.inv x1
      val x2i = FreeGroup.inv x2

      val w = FreeGroup.fromRaw (f2, vec [1, 2, ~2, ~1, 2, 1, 1, ~2])
      val () = check ("FG fromRaw reduce", FreeGroup.toRaw w = vec [2, 1, 1, ~2])
      val () = check ("FG length", FreeGroup.length w = 4)
      val () = check ("FG exponentSum 1", FreeGroup.exponentSum (w, 1) = inf 2)
      val () = check ("FG exponentSum 2", FreeGroup.exponentSum (w, 2) = inf 0)
      val () = check ("FG toString",
                      FreeGroup.toString (f2, w) = "x2 * x1^2 * x2^-1")
      val () = check ("FG toString id", FreeGroup.toString (f2, id2) = "1")

      (* pow & cyclicallyReduce *)
      val w3 = FreeGroup.pow (w, inf 3)
      val () = check ("FG pow 3", w3 = FreeGroup.mul (FreeGroup.mul (w, w), w))
      val wm2 = FreeGroup.pow (w, inf ~2)
      val () = check ("FG pow -2",
                      FreeGroup.mul (wm2, FreeGroup.pow (w, inf 2)) = id2)
      val {reduced = wr, conjugator = wc} = FreeGroup.cyclicallyReduce w
      val () = check ("FG cyclicallyReduce",
                      FreeGroup.toRaw wr = vec [1, 1] andalso FreeGroup.toRaw wc = vec [2]
                      andalso FreeGroup.mul (FreeGroup.mul (wc, wr), FreeGroup.inv wc) = w)

      (* Conjugacy *)
      val u1 = FreeGroup.fromRaw (f2, vec [1, 2, 1, ~2, ~1, 2, 2])
      val conjBy = FreeGroup.fromRaw (f2, vec [2, ~1, 2, 1, 1])
      val v1 = FreeGroup.conjugate (u1, conjBy)
      val () =
        case FreeGroup.isConjugate (u1, v1) of
          NONE => check ("FG isConjugate positive", false)
        | SOME c =>
            check ("FG isConjugate witness", FreeGroup.conjugate (u1, c) = v1)

      val comm = FreeGroup.commutator (x1, x2)
      val commInv = FreeGroup.inv comm
      val () = check ("FG non-conjugate comm vs comm^-1",
                      FreeGroup.isConjugate (comm, commInv) = NONE)

      (* Universal homomorphism into S_4 *)
      val s4Ctx = Perm.groupCtx 4
      val p1 = Perm.fromCycles (4, [[1, 2, 3]])
      val p2 = Perm.fromCycles (4, [[2, 3, 4]])
      val hom = FreeGroup.homFromImages (f2, s4Ctx, Vector.fromList [p1, p2])
      val () = check ("FG hom preserves product",
                      MathMap.applyHom (hom, FreeGroup.mul (u1, conjBy))
                      = Perm.compose (MathMap.applyHom (hom, u1), MathMap.applyHom (hom, conjBy)))
      val () = check ("FG hom preserves inverse",
                      MathMap.applyHom (hom, FreeGroup.inv u1)
                      = Perm.inv (MathMap.applyHom (hom, u1)))

      (* Nielsen reduction: verify N1, N2, N3 AND exact subgroup equivalence *)
      val f3g = FreeGroup.make 3
      (* u2 = u0 * u1 = x1*x3 is genuinely redundant in F_3, u4 is trivial => exact free rank 3 *)
      val rawGens = [
        FreeGroup.fromRaw (f3g, vec [1, 2]),
        FreeGroup.fromRaw (f3g, vec [~2, 3]),
        FreeGroup.fromRaw (f3g, vec [1, 3]),
        FreeGroup.fromRaw (f3g, vec [1, 2, 3, ~2]),
        FreeGroup.fromRaw (f3g, vec [1, 2, 2, 3, ~3, ~2, ~2, ~1]) (* trivial *)
      ]
      val nb = FreeGroup.nielsenBasis bdg (f3g, rawGens)
      val () = check ("FG nielsenBasis non-empty & rank = 3", List.length nb = 3)
      (* Also test rank-4 free subgroup inside F_3 *)
      val rank4Gens = [
        FreeGroup.fromRaw (f3g, vec [1, 2]),
        FreeGroup.fromRaw (f3g, vec [2, 3]),
        FreeGroup.fromRaw (f3g, vec [1, ~3]),
        FreeGroup.fromRaw (f3g, vec [1, 2, 3, ~2])
      ]
      val nb4 = FreeGroup.nielsenBasis bdg (f3g, rank4Gens)
      val h4 = FreeGroup.subgroupFromGens bdg (f3g, rank4Gens)
      val () = check ("FG rank-4 subgroup inside F_3",
                      List.length nb4 = 4 andalso FreeGroup.subgroupRank h4 = 4)

      (* Tricky N3 even-length Nielsen test: [x1*x2, x2^-1*x3, x3^-1*x1] satisfies N1 & N2 but NOT N3 *)
      val n3Input = [
        FreeGroup.fromRaw (f3g, vec [1, 2]),
        FreeGroup.fromRaw (f3g, vec [~2, 3]),
        FreeGroup.fromRaw (f3g, vec [~3, 1])
      ]
      val nb3 = FreeGroup.nielsenBasis bdg (f3g, n3Input)
      val nb3Signed = nb3 @ List.map FreeGroup.inv nb3
      val () = check ("FG tricky N3 rank = 3", List.length nb3 = 3)
      val () = check ("FG tricky N3 satisfied",
        List.all (fn x =>
          List.all (fn y =>
            x = FreeGroup.inv y
            orelse List.all (fn z =>
              y = FreeGroup.inv z
              orelse FreeGroup.length (FreeGroup.mul (FreeGroup.mul (x, y), z))
                     > FreeGroup.length x - FreeGroup.length y + FreeGroup.length z)
              nb3Signed) nb3Signed) nb3Signed)

      (* Stallings folding on index-6 normal subgroup ker(F_2 -> S_3): rank = 6*(2-1)+1 = 7 *)
      val s3Cosets = [
        id2, x1, x2,
        FreeGroup.fromRaw (f2, vec [1, 2]),
        FreeGroup.fromRaw (f2, vec [2, 1]),
        FreeGroup.fromRaw (f2, vec [1, 2, 1])
      ]
      val s3Rels = [
        FreeGroup.fromRaw (f2, vec [1, 1]),
        FreeGroup.fromRaw (f2, vec [2, 2]),
        FreeGroup.fromRaw (f2, vec [1, 2, 1, 2, 1, 2])
      ]
      val kerS3Gens =
        List.concat (List.map (fn r => List.map (fn c => FreeGroup.conjugate (r, c)) s3Cosets) s3Rels)
      val hKerS3 = FreeGroup.subgroupFromGens bdg (f2, kerS3Gens)
      val () = check ("FG ker(F_2 -> S_3) index = 6", FreeGroup.subgroupIndex hKerS3 = SOME (inf 6))
      val () = check ("FG ker(F_2 -> S_3) rank = 7", FreeGroup.subgroupRank hKerS3 = 7)
      val () = check ("FG ker(F_2 -> S_3) contains (x1*x2)^3",
                      FreeGroup.subgroupMember (hKerS3, FreeGroup.fromRaw (f2, vec [1, 2, 1, 2, 1, 2])))
      val () = check ("FG ker(F_2 -> S_3) excludes x1*x2",
                      not (FreeGroup.subgroupMember (hKerS3, FreeGroup.fromRaw (f2, vec [1, 2]))))

      (* Trivial subgroup and F_1 finite-index subgroup *)
      val hTriv2 = FreeGroup.subgroupFromGens bdg (f2, [])
      val () = check ("FG trivial sub rank 0", FreeGroup.subgroupRank hTriv2 = 0)
      val () = check ("FG trivial sub index NONE", FreeGroup.subgroupIndex hTriv2 = NONE)
      val () = check ("FG trivial sub member id", FreeGroup.subgroupMember (hTriv2, id2))
      val () = check ("FG trivial sub non-member x1", not (FreeGroup.subgroupMember (hTriv2, x1)))
      val f1 = FreeGroup.make 1
      val h3f1 = FreeGroup.subgroupFromGens bdg (f1, [FreeGroup.fromRaw (f1, vec [1, 1, 1])])
      val () = check ("FG <x1^3> in F_1 index = 3", FreeGroup.subgroupIndex h3f1 = SOME (inf 3))

      (* groupCtx checks *)
      val ctxF2 = FreeGroup.groupCtx f2
      val ctxF0 = FreeGroup.groupCtx f0
      val () = check ("FG groupCtx F_0 order = 1", #orderOpt ctxF0 = SOME (inf 1) andalso #isAbelian ctxF0)
      val () = check ("FG groupCtx F_2 infinite non-abelian",
                      #orderOpt ctxF2 = NONE andalso not (#isAbelian ctxF2))
      (* Verify N1, N2, N3 on nb *)
      val nbSigned = nb @ List.map FreeGroup.inv nb
      val () = check ("FG Nielsen N1", List.all (fn x => not (FreeGroup.isIdentity x)) nb)
      val () = check ("FG Nielsen N2",
        List.all (fn x =>
          List.all (fn y =>
            x = FreeGroup.inv y
            orelse FreeGroup.length (FreeGroup.mul (x, y))
                   >= Int.max (FreeGroup.length x, FreeGroup.length y))
            nbSigned) nbSigned)
      val () = check ("FG Nielsen N3",
        List.all (fn x =>
          List.all (fn y =>
            x = FreeGroup.inv y
            orelse List.all (fn z =>
              y = FreeGroup.inv z
              orelse FreeGroup.length (FreeGroup.mul (FreeGroup.mul (x, y), z))
                     > FreeGroup.length x - FreeGroup.length y + FreeGroup.length z)
              nbSigned) nbSigned) nbSigned)
      (* Verify subgroup generated by rawGens equals subgroup generated by nb *)
      val hRaw = FreeGroup.subgroupFromGens bdg (f3g, rawGens)
      val hNb = FreeGroup.subgroupFromGens bdg (f3g, nb)
      val () = check ("FG Nielsen rank matches Stallings rank",
                      FreeGroup.subgroupRank hRaw = List.length nb
                      andalso FreeGroup.subgroupRank hNb = List.length nb)
      val () = check ("FG Nielsen subset raw",
                      List.all (fn b => FreeGroup.subgroupMember (hRaw, b)) nb)
      val () = check ("FG raw subset Nielsen",
                      List.all (fn g => FreeGroup.subgroupMember (hNb, g)) rawGens)

      (* Stallings graph foldings: index-2 subgroups and intersection (Howson property) *)
      (* H1 = even x1 exponent sum: index 2, rank 3 *)
      val h1 = FreeGroup.subgroupFromGens bdg (f2, [
        FreeGroup.fromRaw (f2, vec [1, 1]),
        x2,
        FreeGroup.fromRaw (f2, vec [1, 2, ~1])
      ])
      val () = check ("FG H1 index = 2", FreeGroup.subgroupIndex h1 = SOME (inf 2))
      val () = check ("FG H1 rank = 3", FreeGroup.subgroupRank h1 = 3)
      val () = check ("FG H1 basis size = 3", List.length (FreeGroup.subgroupBasis h1) = 3)
      val () = check ("FG H1 member x1*x2*x1",
                      FreeGroup.subgroupMember (h1, FreeGroup.fromRaw (f2, vec [1, 2, 1])))
      val () = check ("FG H1 non-member x1*x2",
                      not (FreeGroup.subgroupMember (h1, FreeGroup.fromRaw (f2, vec [1, 2]))))

      (* H2 = even x2 exponent sum: index 2, rank 3 *)
      val h2 = FreeGroup.subgroupFromGens bdg (f2, [
        x1,
        FreeGroup.fromRaw (f2, vec [2, 2]),
        FreeGroup.fromRaw (f2, vec [2, 1, ~2])
      ])
      val () = check ("FG H2 index = 2", FreeGroup.subgroupIndex h2 = SOME (inf 2))

      (* H1 cap H2 = even x1 AND even x2 exponent sums: index 4, rank 4*(2-1)+1 = 5! *)
      val h12 = FreeGroup.subgroupIntersect bdg (h1, h2)
      val () = check ("FG H1 cap H2 index = 4", FreeGroup.subgroupIndex h12 = SOME (inf 4))
      val () = check ("FG H1 cap H2 rank = 5", FreeGroup.subgroupRank h12 = 5)
      val () = check ("FG H1 cap H2 contains [x1, x2]", FreeGroup.subgroupMember (h12, comm))
      val () = check ("FG H1 cap H2 excludes x1^2*x2",
                      not (FreeGroup.subgroupMember (h12, FreeGroup.fromRaw (f2, vec [1, 1, 2]))))
      val () = check ("FG H1 cap H2 basis all in H1 and H2",
                      List.all (fn b =>
                        FreeGroup.subgroupMember (h1, b) andalso FreeGroup.subgroupMember (h2, b))
                        (FreeGroup.subgroupBasis h12))

      (* Infinite-index subgroup and intersection *)
      val hInf = FreeGroup.subgroupFromGens bdg (f2, [
        FreeGroup.fromRaw (f2, vec [1, 1]),
        FreeGroup.fromRaw (f2, vec [1, 2, ~1])
      ])
      val () = check ("FG hInf index = NONE", FreeGroup.subgroupIndex hInf = NONE)
      val () = check ("FG hInf rank = 2", FreeGroup.subgroupRank hInf = 2)
      val hInfCap = FreeGroup.subgroupIntersect bdg (hInf, h2)
      val () = check ("FG hInf cap H2 index = NONE", FreeGroup.subgroupIndex hInfCap = NONE)
      val () = check ("FG hInf cap H2 contains x1^2",
                      FreeGroup.subgroupMember (hInfCap, FreeGroup.fromRaw (f2, vec [1, 1])))
      val () = check ("FG hInf cap H2 excludes x1*x2*x1^-1",
                      not (FreeGroup.subgroupMember (hInfCap, FreeGroup.fromRaw (f2, vec [1, 2, ~1]))))
      val () = check ("FG hInf cap H2 contains x1*x2^2*x1^-1",
                      FreeGroup.subgroupMember (hInfCap, FreeGroup.fromRaw (f2, vec [1, 2, 2, ~1])))

      (* Free-group automorphisms (Whitehead / Nielsen) *)
      val () = check ("FG auto F_0", FreeGroup.isFreeAutomorphism bdg (f0, Vector.fromList []))
      val () = check ("FG auto Whitehead 1",
                      FreeGroup.isFreeAutomorphism bdg
                        (f2, Vector.fromList [FreeGroup.mul (x1, x2), x2]))
      val () = check ("FG auto Whitehead 2",
                      FreeGroup.isFreeAutomorphism bdg
                        (f2, Vector.fromList [x2i, FreeGroup.mul (x1, FreeGroup.pow (x2, inf 3))]))
      val () = check ("FG auto F_3 triangular",
                      FreeGroup.isFreeAutomorphism bdg
                        (f3g, Vector.fromList [
                          FreeGroup.fromRaw (f3g, vec [1, 2, 3]),
                          FreeGroup.fromRaw (f3g, vec [2, 3]),
                          FreeGroup.fromRaw (f3g, vec [~3])
                        ]))
      val () = check ("FG non-auto (x1^2, x2)",
                      not (FreeGroup.isFreeAutomorphism bdg
                        (f2, Vector.fromList [FreeGroup.fromRaw (f2, vec [1, 1]), x2])))
      val () = check ("FG non-auto (x1*x2, x2*x1)",
                      not (FreeGroup.isFreeAutomorphism bdg
                        (f2, Vector.fromList [FreeGroup.mul (x1, x2), FreeGroup.mul (x2, x1)])))

      (* Error and budget checks *)
      val () = checkRaisesKind ("FG make neg", MathError.Domain, fn () => FreeGroup.make ~1)
      val () = checkRaisesKind ("FG makeNamed dup", MathError.Domain, fn () => FreeGroup.makeNamed ["a", "a"])
      val () = checkRaisesKind ("FG fromRaw 0", MathError.Domain, fn () => FreeGroup.fromRaw (f2, vec [0]))
      val smallFsa : FreeGroup.budget = {
        math = MathBudget.default,
        maxCosets = 100, maxBacktrackNodes = 100, maxRewriteRules = 100,
        maxFsaStates = 2, maxSubgroups = 10, maxCompTreeDepth = 4
      }
      val () = checkRaisesKind ("FG Stallings budget", MathError.Budget, fn () =>
        FreeGroup.subgroupFromGens smallFsa (f2, [FreeGroup.fromRaw (f2, vec [1, 2, 1, 2, 1])]))
    in
      ()
    end

  (* =====================================================================
     3. BraidGroup (H82) tests
     ===================================================================== *)

  fun evalLaurent1 (ctx : 'a RingCtx.ring_ctx) (p : BraidGroup.laurent_poly, tVal : 'a) : 'a =
    let
      fun term (e, c) =
        #mul ctx (#fromInt ctx c, RingCtx.pow ctx (tVal, inf e))
    in
      List.foldl (fn (tm, acc) => #add ctx (acc, term tm)) (#zero ctx) p
    end

  fun evalLaurent2 (ctx : 'a RingCtx.ring_ctx) (p : BraidGroup.laurent2_poly, qVal : 'a, tVal : 'a) : 'a =
    let
      fun term (qe, te, c) =
        #mul ctx (#fromInt ctx c,
                  #mul ctx (RingCtx.pow ctx (qVal, inf qe), RingCtx.pow ctx (tVal, inf te)))
    in
      List.foldl (fn (tm, acc) => #add ctx (acc, term tm)) (#zero ctx) p
    end

  fun matMap (f : 'a -> 'b) (m : 'a MatCtx.mat) : 'b MatCtx.mat =
    Vector.map (fn row => Vector.map f row) m

  fun matEq (eq : 'a * 'a -> bool) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    Vector.length a = Vector.length b
    andalso
    let
      val r = Vector.length a
      fun goR i =
        if i >= r then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val c = Vector.length ra
            fun goC j =
              if j >= c then true
              else eq (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goC (j + 1)
          in
            Vector.length rb = c andalso goC 0 andalso goR (i + 1)
          end
    in
      goR 0
    end

  fun testBraidPresentation (c : counters) (tag : string, n : int, pres : BraidGroup.presentation) : unit =
    let
      val check = check c
      val bdg = defaultBudget
      val g = BraidGroup.make (n, pres)
      val id = BraidGroup.identity g
      val del = BraidGroup.fundamentalElement g
      val gens = BraidGroup.artinGenerators g
      val () = check (tag ^ ": strands", BraidGroup.strands g = n)
      val () = check (tag ^ ": presentationKind", BraidGroup.presentationKind g = pres)
      val () = check (tag ^ ": gen count", List.length gens = n - 1)

      (* Artin braid relations *)
      val () =
        let
          fun checkAdj i =
            if i >= n - 1 then ()
            else
              let
                val si = BraidGroup.artinGenerator (g, i)
                val sj = BraidGroup.artinGenerator (g, i + 1)
                val lhs = BraidGroup.mul (g, BraidGroup.mul (g, si, sj), si)
                val rhs = BraidGroup.mul (g, BraidGroup.mul (g, sj, si), sj)
              in
                check (tag ^ ": braid rel " ^ Int.toString i, lhs = rhs);
                checkAdj (i + 1)
              end
          fun checkFar (i, j) =
            if i >= n - 2 then ()
            else if j >= n then checkFar (i + 1, i + 3)
            else
              let
                val si = BraidGroup.artinGenerator (g, i)
                val sj = BraidGroup.artinGenerator (g, j)
              in
                check (tag ^ ": far comm " ^ Int.toString i ^ "," ^ Int.toString j,
                       BraidGroup.mul (g, si, sj) = BraidGroup.mul (g, sj, si));
                checkFar (i, j + 1)
              end
        in
          checkAdj 1;
          checkFar (1, 3)
        end

      (* BKL relations *)
      val () =
        if n >= 3 then
          let
            val a12 = BraidGroup.bklGenerator (g, 1, 2)
            val a23 = BraidGroup.bklGenerator (g, 2, 3)
            val a13 = BraidGroup.bklGenerator (g, 1, 3)
            val p1 = BraidGroup.mul (g, a12, a13)
            val p2 = BraidGroup.mul (g, a13, a23)
            val p3 = BraidGroup.mul (g, a23, a12)
          in
            check (tag ^ ": BKL triple rel 1", p1 = p2);
            check (tag ^ ": BKL triple rel 2", p2 = p3)
          end
        else ()
      val () =
        if n >= 4 then
          let
            val a14 = BraidGroup.bklGenerator (g, 1, 4)
            val a23 = BraidGroup.bklGenerator (g, 2, 3)
          in
            check (tag ^ ": BKL nested comm a14*a23",
                   BraidGroup.mul (g, a14, a23) = BraidGroup.mul (g, a23, a14))
          end
        else ()

      (* Central element Delta^2 (Artin) or delta^n (BKL) commutes with all generators *)
      val central =
        case pres of
          BraidGroup.Artin => BraidGroup.pow (g, del, inf 2)
        | BraidGroup.Bkl => BraidGroup.pow (g, del, inf n)
      val () = check (tag ^ ": central pure", BraidGroup.isPure (g, central))
      val () = check (tag ^ ": central commutes",
                      List.all (fn s => BraidGroup.mul (g, central, s) = BraidGroup.mul (g, s, central)) gens)

      (* Round-trip normal forms, left vs right NF, inv, pow, inducedPerm *)
      val sampleWords =
        if n = 2 then [vec [1, 1, 1], vec [~1, ~1]]
        else if n = 3 then
          [vec [1, 2, ~1, 2, 2, ~1], vec [~2, ~1, 2, 1, 1, ~2], vec [1, 2, 1, 2, 1, 2]]
        else
          [vec [1, 3, 1], vec [1, 2, 3, ~1, ~2, 3, 2, ~1], vec [~3, 2, 1, ~2, 3, 1, ~2]]
      val () =
        List.app (fn w =>
          let
            val b = BraidGroup.fromArtinWord (g, w)
            val bInv = BraidGroup.inv (g, b)
            val rt = BraidGroup.fromArtinWord (g, BraidGroup.toArtinWord (g, b))
            val lnf = BraidGroup.leftNormalForm (g, b)
            val rnf = BraidGroup.rightNormalForm (g, b)
            val (cyc, cCyc) = BraidGroup.cycling (g, b)
            val (dec, cDec) = BraidGroup.decycling (g, b)
            (* Reconstruct from right normal form: Delta^inf * prod(rnf.factors) *)
            fun simpleFromPerm p =
              if p = Perm.identity n then id
              else
                case pres of
                  BraidGroup.Artin =>
                    let
                      (* Rebuild via Artin reduced word *)
                      val pv = Perm.toImages p
                      val a = Array.tabulate (n, fn i => Vector.sub (pv, i))
                      fun findD i =
                        if i >= n - 1 then NONE
                        else if Array.sub (a, i) > Array.sub (a, i + 1) then SOME i
                        else findD (i + 1)
                      fun go acc =
                        case findD 0 of
                          NONE => BraidGroup.fromArtinWord (g, Vector.fromList (List.rev acc))
                        | SOME i =>
                            let val t = Array.sub (a, i)
                            in Array.update (a, i, Array.sub (a, i + 1));
                               Array.update (a, i + 1, t);
                               go ((i + 1) :: acc)
                            end
                    in go [] end
                | BraidGroup.Bkl =>
                    let
                      val cycs = Perm.cycles p
                      fun cycBraid cyc =
                        case cyc of
                          [] => id
                        | [_] => id
                        | _ =>
                            let
                              fun pairs ([], acc) = acc
                                | pairs ([_], acc) = acc
                                | pairs (x :: (rs as y :: _), acc) =
                                    pairs (rs, BraidGroup.bklGenerator (g, x, y) :: acc)
                            in
                              List.foldl (fn (x, acc) => BraidGroup.mul (g, acc, x)) id (pairs (cyc, []))
                            end
                    in
                      List.foldl (fn (c, acc) => BraidGroup.mul (g, acc, cycBraid c)) id cycs
                    end
            val rnfRebuilt =
              List.foldl
                (fn (f, acc) => BraidGroup.mul (g, acc, simpleFromPerm f))
                (BraidGroup.pow (g, del, inf (#infimum rnf)))
                (#factors rnf)
          in
            check (tag ^ ": to/fromArtinWord", rt = b);
            check (tag ^ ": inv canonical roundtrip",
                   BraidGroup.fromArtinWord (g, BraidGroup.toArtinWord (g, bInv)) = bInv);
            check (tag ^ ": b * b^-1 = 1", BraidGroup.mul (g, b, bInv) = id);
            check (tag ^ ": b^-1 * b = 1", BraidGroup.mul (g, bInv, b) = id);
            check (tag ^ ": inf/sup/len consistent",
                   #infimum lnf = BraidGroup.infimum (g, b)
                   andalso #infimum rnf = #infimum lnf
                   andalso List.length (#factors rnf) = BraidGroup.canonicalLength (g, b)
                   andalso BraidGroup.supremum (g, b) = #infimum lnf + List.length (#factors lnf));
            check (tag ^ ": rightNormalForm reconstructs b", rnfRebuilt = b);
            check (tag ^ ": cycling conjugator exact", BraidGroup.conjugate (g, b, cCyc) = cyc);
            check (tag ^ ": decycling conjugator exact", BraidGroup.conjugate (g, b, cDec) = dec)
          end) sampleWords

      (* Ultra-summit conjugacy & centralizer tests *)
      val () =
        if n >= 3 then
          let
            val u =
              if n = 3 then BraidGroup.fromArtinWord (g, vec [1, 1, 2, ~1])
              else BraidGroup.fromArtinWord (g, vec [1, 2, 3, 1, ~2])
            val conjW =
              if n = 3 then BraidGroup.fromArtinWord (g, vec [2, ~1, 2, 2, ~1])
              else BraidGroup.fromArtinWord (g, vec [3, ~2, 1, 3, ~1, 2])
            val v = BraidGroup.conjugate (g, u, conjW)
            val () =
              case BraidGroup.isConjugate bdg (g, u, v) of
                MathError.Decided (SOME c) =>
                  check (tag ^ ": isConjugate exact witness",
                         BraidGroup.conjugate (g, u, c) = v)
              | _ => check (tag ^ ": isConjugate found", false)
            val () =
              case BraidGroup.ultraSummitSet bdg (g, u) of
                MathError.Decided uss =>
                  check (tag ^ ": USS non-empty", not (List.null uss))
              | MathError.Undetermined _ => check (tag ^ ": USS decided", false)
            val () =
              case BraidGroup.centralizer bdg (g, u) of
                MathError.Decided cgens =>
                  (check (tag ^ ": centralizer non-empty", not (List.null cgens));
                   check (tag ^ ": centralizer gens commute",
                          List.all (fn h => BraidGroup.mul (g, u, h) = BraidGroup.mul (g, h, u)) cgens))
              | MathError.Undetermined _ => check (tag ^ ": centralizer decided", false)
          in
            ()
          end
        else ()
    in
      ()
    end

  fun testBraidRepresentations (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x
      val ratRing = #ring RingCtx.ratFieldCtx
      val ratEq = #equal ratRing
      val qVal = Rational.make (inf 3, inf 5)
      val tVal = Rational.make (inf 7, inf 2)
      val tBurau = Rational.make (inf 2, inf 3)

      fun verifyRepsOn n =
        let
          val g = BraidGroup.make (n, BraidGroup.Artin)
          val tag = "Rep B_" ^ Int.toString n
          val gens = BraidGroup.artinGenerators g
          val id = BraidGroup.identity g

          (* Check Burau & LK braid relations, inverses, and hom law *)
          fun checkAdj i =
            if i >= n - 1 then ()
            else
              let
                val si = BraidGroup.artinGenerator (g, i)
                val sj = BraidGroup.artinGenerator (g, i + 1)
                val w1 = BraidGroup.fromArtinWord (g, vec [i, i + 1, i])
                val w2 = BraidGroup.fromArtinWord (g, vec [i + 1, i, i + 1])
                (* Directly multiply generator matrices via burauAt & lawrenceKrammerAt *)
                val bi = BraidGroup.burauAt {reduced = false} ratRing (g, si, tBurau)
                val bj = BraidGroup.burauAt {reduced = false} ratRing (g, sj, tBurau)
                val bri = BraidGroup.burauAt {reduced = true} ratRing (g, si, tBurau)
                val brj = BraidGroup.burauAt {reduced = true} ratRing (g, sj, tBurau)
                val lki = BraidGroup.lawrenceKrammerAt ratRing (g, si, qVal, tVal)
                val lkj = BraidGroup.lawrenceKrammerAt ratRing (g, sj, qVal, tVal)
                val mulM = MatCtx.mul ratRing
              in
                check (tag ^ ": Burau unred braid rel",
                       matEq ratEq (mulM (mulM (bi, bj), bi), mulM (mulM (bj, bi), bj)));
                check (tag ^ ": Burau red braid rel",
                       matEq ratEq (mulM (mulM (bri, brj), bri), mulM (mulM (brj, bri), brj)));
                check (tag ^ ": LK braid rel",
                       matEq ratEq (mulM (mulM (lki, lkj), lki), mulM (mulM (lkj, lki), lkj)));
                check (tag ^ ": LK Laurent braid rel",
                       BraidGroup.lawrenceKrammerLaurent (g, w1)
                       = BraidGroup.lawrenceKrammerLaurent (g, w2));
                checkAdj (i + 1)
              end
          val () = checkAdj 1

          (* Verify inverse matrices and specialization consistency *)
          val testBraid =
            if n = 2 then BraidGroup.fromArtinWord (g, vec [1, 1, 1])
            else if n = 3 then BraidGroup.fromArtinWord (g, vec [1, 2, ~1, 2, 1])
            else if n = 4 then BraidGroup.fromArtinWord (g, vec [1, 2, ~3, 1, ~2, 3])
            else BraidGroup.fromArtinWord (g, vec [1, 4, 2, ~3, 1, ~4, 2])
          val testBraid2 =
            if n = 2 then BraidGroup.fromArtinWord (g, vec [~1, ~1])
            else if n = 3 then BraidGroup.fromArtinWord (g, vec [~2, 1, 1, ~2])
            else BraidGroup.fromArtinWord (g, vec [3, ~1, 2, ~3, 1])
          val prod = BraidGroup.mul (g, testBraid, testBraid2)
          val invB = BraidGroup.inv (g, testBraid)

          val bL = BraidGroup.burauLaurent {reduced = false} (g, testBraid)
          val bAt = BraidGroup.burauAt {reduced = false} ratRing (g, testBraid, tBurau)
          val bSpec = matMap (fn p => evalLaurent1 ratRing (p, tBurau)) bL
          val () = check (tag ^ ": Burau unred Laurent vs At", matEq ratEq (bSpec, bAt))

          val brL = BraidGroup.burauLaurent {reduced = true} (g, testBraid)
          val brAt = BraidGroup.burauAt {reduced = true} ratRing (g, testBraid, tBurau)
          val brSpec = matMap (fn p => evalLaurent1 ratRing (p, tBurau)) brL
          val () = check (tag ^ ": Burau red Laurent vs At", matEq ratEq (brSpec, brAt))

          val lkL = BraidGroup.lawrenceKrammerLaurent (g, testBraid)
          val lkAt = BraidGroup.lawrenceKrammerAt ratRing (g, testBraid, qVal, tVal)
          val lkSpec = matMap (fn p => evalLaurent2 ratRing (p, qVal, tVal)) lkL
          val () = check (tag ^ ": LK Laurent vs At", matEq ratEq (lkSpec, lkAt))

          val mulM = MatCtx.mul ratRing
          val lkAt2 = BraidGroup.lawrenceKrammerAt ratRing (g, testBraid2, qVal, tVal)
          val lkProd = BraidGroup.lawrenceKrammerAt ratRing (g, prod, qVal, tVal)
          val lkInv = BraidGroup.lawrenceKrammerAt ratRing (g, invB, qVal, tVal)
          val lkId = BraidGroup.lawrenceKrammerAt ratRing (g, id, qVal, tVal)
          val () = check (tag ^ ": LK hom law", matEq ratEq (mulM (lkAt, lkAt2), lkProd))
          val () = check (tag ^ ": LK inverse law", matEq ratEq (mulM (lkAt, lkInv), lkId))

          (* Unreduced Burau at t = 1 equals permutation matrix of inducedPerm *)
          val bAt1 = BraidGroup.burauAt {reduced = false} RingCtx.intRingCtx (g, testBraid, inf 1)
          val perm = BraidGroup.inducedPerm (g, testBraid)
          val permMat =
            Vector.tabulate (n, fn r =>
              Vector.tabulate (n, fn c =>
                if Perm.apply (perm, r + 1) = c + 1 then inf 1 else inf 0))
          val () = check (tag ^ ": Burau(t=1) = inducedPerm matrix", bAt1 = permMat)
        in
          ignore gens
        end

      val () = verifyRepsOn 2
      val () = verifyRepsOn 3
      val () = verifyRepsOn 4
      val () = verifyRepsOn 5

      (* Non-conjugate braids with SAME exponent sum and SAME induced perm *)
      val bdg = defaultBudget
      val b3 = BraidGroup.make (3, BraidGroup.Artin)
      val b3u = BraidGroup.fromArtinWord (b3, vec [1, 1, 1, 1, 2, 2]) (* pure, exp sum 6, non-central *)
      val b3v = BraidGroup.pow (b3, BraidGroup.fundamentalElement b3, inf 2) (* pure, exp sum 6, central *)
      val () = check ("B_3 non-conjugate pure braids",
                      BraidGroup.isConjugate bdg (b3, b3u, b3v) = MathError.Decided NONE)

      val b4 = BraidGroup.make (4, BraidGroup.Artin)
      val b4u = BraidGroup.fromArtinWord (b4, vec [1, 1, 2, 2]) (* pure, exp sum 4, strands 1-2-3 *)
      val b4v = BraidGroup.fromArtinWord (b4, vec [1, 1, 3, 3]) (* pure, exp sum 4, split {1,2}+{3,4} *)
      val () = check ("B_4 non-conjugate pure braids",
                      BraidGroup.isConjugate bdg (b4, b4u, b4v) = MathError.Decided NONE)

      (* Left vs Right normal form difference on s1 * s3 * s1 in B_4 *)
      val s131 = BraidGroup.fromArtinWord (b4, vec [1, 3, 1])
      val lnf131 = BraidGroup.leftNormalForm (b4, s131)
      val rnf131 = BraidGroup.rightNormalForm (b4, s131)
      val () = check ("B_4 left vs right NF distinct factors",
                      #factors lnf131 <> #factors rnf131)

      (* Lawrence-Krammer faithfulness check on non-trivial pure commutator in B_4 *)
      val c1 = BraidGroup.fromArtinWord (b4, vec [1, 1, ~2, ~2])
      val c2 = BraidGroup.fromArtinWord (b4, vec [2, 2, ~3, ~3])
      val pComm = BraidGroup.commutator (b4, c1, c2)
      val () = check ("B_4 pure commutator non-trivial", pComm <> BraidGroup.identity b4)
      val () = check ("B_4 LK detects pure commutator",
                      BraidGroup.lawrenceKrammerLaurent (b4, pComm)
                      <> BraidGroup.lawrenceKrammerLaurent (b4, BraidGroup.identity b4))

      (* Cross-presentation consistency: Artin vs BKL agree identically on representations, perm, and conjugacy *)
      val b4Bkl = BraidGroup.make (4, BraidGroup.Bkl)
      val wCross = vec [1, 2, ~3, 2, ~1, 3, 2, ~1]
      val b4ArtElt = BraidGroup.fromArtinWord (b4, wCross)
      val b4BklElt = BraidGroup.fromArtinWord (b4Bkl, wCross)
      val () = check ("B_4 Artin vs Bkl inducedPerm",
                      BraidGroup.inducedPerm (b4, b4ArtElt) = BraidGroup.inducedPerm (b4Bkl, b4BklElt))
      val () = check ("B_4 Artin vs Bkl Burau",
                      BraidGroup.burauLaurent {reduced = true} (b4, b4ArtElt)
                      = BraidGroup.burauLaurent {reduced = true} (b4Bkl, b4BklElt))
      val () = check ("B_4 Artin vs Bkl LK",
                      BraidGroup.lawrenceKrammerLaurent (b4, b4ArtElt)
                      = BraidGroup.lawrenceKrammerLaurent (b4Bkl, b4BklElt))
      (* Pseudo-Anosov conjugacy in B_4 Artin & Bkl *)
      val paArt = BraidGroup.fromArtinWord (b4, vec [1, ~2, 3])
      val paConjArt = BraidGroup.fromArtinWord (b4, vec [2, ~1, 3, 2, ~3, 1])
      val paTargetArt = BraidGroup.conjugate (b4, paArt, paConjArt)
      val () =
        case BraidGroup.isConjugate bdg (b4, paArt, paTargetArt) of
          MathError.Decided (SOME cw) =>
            check ("B_4 Artin pseudo-Anosov conjugacy witness",
                   BraidGroup.conjugate (b4, paArt, cw) = paTargetArt)
        | _ => check ("B_4 Artin pseudo-Anosov conjugacy found", false)
      val paBkl = BraidGroup.fromArtinWord (b4Bkl, vec [1, ~2, 3])
      val paConjBkl = BraidGroup.fromArtinWord (b4Bkl, vec [2, ~1, 3, 2, ~3, 1])
      val paTargetBkl = BraidGroup.conjugate (b4Bkl, paBkl, paConjBkl)
      val () =
        case BraidGroup.isConjugate bdg (b4Bkl, paBkl, paTargetBkl) of
          MathError.Decided (SOME cw) =>
            check ("B_4 Bkl pseudo-Anosov conjugacy witness",
                   BraidGroup.conjugate (b4Bkl, paBkl, cw) = paTargetBkl)
        | _ => check ("B_4 Bkl pseudo-Anosov conjugacy found", false)
      (* Centralizer of Delta in B_3 Artin = <Delta>, centralizer of Delta^2 = B_3 *)
      val () =
        case BraidGroup.centralizer bdg (b3, BraidGroup.fundamentalElement b3) of
          MathError.Decided cgs =>
            check ("B_3 centralizer(Delta) = [Delta]", cgs = [BraidGroup.fundamentalElement b3])
        | _ => check ("B_3 centralizer(Delta) decided", false)
      val () =
        case BraidGroup.centralizer bdg (b3, BraidGroup.pow (b3, BraidGroup.fundamentalElement b3, inf 2)) of
          MathError.Decided cgs =>
            check ("B_3 centralizer(Delta^2) has 2 gens", List.length cgs = 2)
        | _ => check ("B_3 centralizer(Delta^2) decided", false)
      val b3Ctx = BraidGroup.groupCtx b3
      val () = check ("B_3 groupCtx infinite non-abelian",
                      #orderOpt b3Ctx = NONE andalso not (#isAbelian b3Ctx))

      (* Error checks: non-invertible specialization raises DivByZero *)
      val () = checkRaisesKind ("Burau t=0 DivByZero", MathError.DivByZero, fn () =>
        BraidGroup.burauAt {reduced = true} ratRing (b3, BraidGroup.artinGenerator (b3, 1), Rational.zero))
      val () = checkRaisesKind ("LK q=0 DivByZero", MathError.DivByZero, fn () =>
        BraidGroup.lawrenceKrammerAt ratRing (b3, BraidGroup.artinGenerator (b3, 1), Rational.zero, tVal))
      val () = checkRaisesKind ("BraidGroup make n<2", MathError.Domain, fn () =>
        BraidGroup.make (1, BraidGroup.Artin))

      (* Budget check on USS *)
      val zeroNodeBdg : BraidGroup.budget = {
        math = MathBudget.default,
        maxCosets = 10, maxBacktrackNodes = 0, maxRewriteRules = 10,
        maxFsaStates = 10, maxSubgroups = 10, maxCompTreeDepth = 4
      }
      val () =
        case BraidGroup.ultraSummitSet zeroNodeBdg (b3, b3u) of
          MathError.Undetermined _ => check ("B_3 USS budget Undetermined", true)
        | MathError.Decided _ => check ("B_3 USS budget Undetermined", false)
    in
      ()
    end

  fun testBraidGroup (c : counters) : unit =
    (testBraidPresentation c ("B_2 Artin", 2, BraidGroup.Artin);
     testBraidPresentation c ("B_2 Bkl", 2, BraidGroup.Bkl);
     testBraidPresentation c ("B_3 Artin", 3, BraidGroup.Artin);
     testBraidPresentation c ("B_3 Bkl", 3, BraidGroup.Bkl);
     testBraidPresentation c ("B_4 Artin", 4, BraidGroup.Artin);
     testBraidPresentation c ("B_4 Bkl", 4, BraidGroup.Bkl);
     testBraidPresentation c ("B_5 Artin", 5, BraidGroup.Artin);
     testBraidPresentation c ("B_5 Bkl", 5, BraidGroup.Bkl);
     testBraidRepresentations c)

  (* =====================================================================
     4. RwsMonoid (H87) tests
     ===================================================================== *)

  fun testRwsMonoid (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x
      val bdg = defaultBudget

      (* 1. Bicyclic monoid <a, b | ab = 1> *)
      val bicyc0 = RwsMonoid.fromRelations (2, RwsMonoid.ShortLex, [(vec [1, 2], vec [])])
      val bicyc =
        case RwsMonoid.knuthBendix bdg bicyc0 of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "bicyclic completion failed"
      val () = check ("RWS bicyclic confluent", RwsMonoid.isConfluent bicyc)
      val () = check ("RWS bicyclic verifyConfluent", RwsMonoid.verifyConfluent bdg bicyc)
      val () = check ("RWS bicyclic reduce",
                      RwsMonoid.reduce (bicyc, vec [1, 2, 1, 2, 2, 1]) = vec [2, 1])
      val () = check ("RWS bicyclic mul",
                      RwsMonoid.mul (bicyc, vec [2, 1, 1], vec [2, 2, 1]) = vec [2, 1])
      val () = check ("RWS bicyclic infinite",
                      RwsMonoid.orderOpt bdg bicyc = MathError.Decided NONE)
      val bicycWords5 = RwsMonoid.enumerateWords bdg (bicyc, 5)
      val () = check ("RWS bicyclic enum len<=5 = 21", List.length bicycWords5 = 21)

      (* 2. Coxeter group S_3 (order 6) *)
      val s3Raw = RwsMonoid.fromRelations (2, RwsMonoid.ShortLex, [
        (vec [1, 1], vec []),
        (vec [2, 2], vec []),
        (vec [1, 2, 1], vec [2, 1, 2])
      ])
      val s3Rws =
        case RwsMonoid.knuthBendix bdg s3Raw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "S_3 KB failed"
      val () = check ("RWS S_3 verifyConfluent", RwsMonoid.verifyConfluent bdg s3Rws)
      val () = check ("RWS S_3 order = 6", RwsMonoid.orderOpt bdg s3Rws = MathError.Decided (SOME (inf 6)))
      val () = check ("RWS S_3 equalWord",
                      RwsMonoid.equalWord (s3Rws, vec [1, 2, 1], vec [2, 1, 2]))

      (* 3. Coxeter group S_4 (order 24) *)
      val s4Raw = RwsMonoid.fromRelations (3, RwsMonoid.ShortLex, [
        (vec [1, 1], vec []),
        (vec [2, 2], vec []),
        (vec [3, 3], vec []),
        (vec [1, 3], vec [3, 1]),
        (vec [1, 2, 1], vec [2, 1, 2]),
        (vec [2, 3, 2], vec [3, 2, 3])
      ])
      val () = check ("RWS S_4 raw not confluent", not (RwsMonoid.isConfluent s4Raw))
      val () = check ("RWS S_4 raw verifyConfluent = false", not (RwsMonoid.verifyConfluent bdg s4Raw))
      val s4Rws =
        case RwsMonoid.knuthBendix bdg s4Raw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "S_4 KB failed"
      val () = check ("RWS S_4 verifyConfluent", RwsMonoid.verifyConfluent bdg s4Rws)
      val () = check ("RWS S_4 order = 24", RwsMonoid.orderOpt bdg s4Rws = MathError.Decided (SOME (inf 24)))
      val () = check ("RWS S_4 enum len<=6 = 24",
                      List.length (RwsMonoid.enumerateWords bdg (s4Rws, 6)) = 24)

      (* 4. 0-Hecke monoids H_3(0) (order 6) and H_4(0) (order 24) *)
      val h4Raw = RwsMonoid.fromRelations (3, RwsMonoid.ShortLex, [
        (vec [1, 1], vec [1]),
        (vec [2, 2], vec [2]),
        (vec [3, 3], vec [3]),
        (vec [1, 3], vec [3, 1]),
        (vec [1, 2, 1], vec [2, 1, 2]),
        (vec [2, 3, 2], vec [3, 2, 3])
      ])
      val h4Rws =
        case RwsMonoid.knuthBendix bdg h4Raw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "H_4(0) KB failed"
      val () = check ("RWS H_4(0) verifyConfluent", RwsMonoid.verifyConfluent bdg h4Rws)
      val () = check ("RWS H_4(0) order = 24", RwsMonoid.orderOpt bdg h4Rws = MathError.Decided (SOME (inf 24)))

      (* 5. Non-group finite monoid <a | a^5 = a^2> (order 5) *)
      val cycMon = RwsMonoid.fromRelations (1, RwsMonoid.ShortLex, [(vec [1, 1, 1, 1, 1], vec [1, 1])])
      val () = check ("RWS cyclic monoid order = 5",
                      RwsMonoid.orderOpt bdg cycMon = MathError.Decided (SOME (inf 5)))

      (* 6. Plactic monoid of degree 3 (Knuth relations on {1, 2, 3}) *)
      val placticRaw = RwsMonoid.fromRelations (3, RwsMonoid.ShortLex, [
        (vec [2, 1, 3], vec [2, 3, 1]),
        (vec [1, 3, 2], vec [3, 1, 2]),
        (vec [2, 1, 2], vec [2, 2, 1]),
        (vec [3, 1, 3], vec [3, 3, 1]),
        (vec [3, 2, 3], vec [3, 3, 2]),
        (vec [1, 2, 1], vec [2, 1, 1]),
        (vec [1, 3, 1], vec [3, 1, 1]),
        (vec [2, 3, 2], vec [3, 2, 2])
      ])
      val plactic =
        case RwsMonoid.knuthBendix bdg placticRaw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "Plactic(3) KB failed"
      val () = check ("RWS Plactic(3) verifyConfluent", RwsMonoid.verifyConfluent bdg plactic)
      val () = check ("RWS Plactic(3) infinite", RwsMonoid.orderOpt bdg plactic = MathError.Decided NONE)
      val () = check ("RWS Plactic(3) Knuth eq",
                      RwsMonoid.equalWord (plactic, vec [2, 3, 1, 2], vec [2, 1, 3, 2]))
      val () = check ("RWS Plactic(3) distinct tableaux",
                      not (RwsMonoid.equalWord (plactic, vec [1, 2, 3], vec [3, 2, 1])))

      (* 7. WtLex ordering: <a, b | a = b^2, b^3 = 1> with weights [3, 1] => a -> b^2, order 3 *)
      val wtRaw = RwsMonoid.fromRelations (2, RwsMonoid.WtLex (vec [3, 1]), [
        (vec [1], vec [2, 2]),
        (vec [2, 2, 2], vec [])
      ])
      val wtRws =
        case RwsMonoid.knuthBendix bdg wtRaw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "WtLex KB failed"
      val () = check ("RWS WtLex verifyConfluent", RwsMonoid.verifyConfluent bdg wtRws)
      val () = check ("RWS WtLex reduce a -> b^2", RwsMonoid.reduce (wtRws, vec [1]) = vec [2, 2])
      val () = check ("RWS WtLex order = 3", RwsMonoid.orderOpt bdg wtRws = MathError.Decided (SOME (inf 3)))

      (* 8. WreathProd ordering: S_3 = <a, b | a^3 = 1, b^2 = 1, b*a = a^2*b> with levels [1, 2] *)
      val wrRaw = RwsMonoid.fromRelations (2, RwsMonoid.WreathProd (vec [1, 2]), [
        (vec [1, 1, 1], vec []),
        (vec [2, 2], vec []),
        (vec [2, 1], vec [1, 1, 2])
      ])
      val wrRws =
        case RwsMonoid.knuthBendix bdg wrRaw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "WreathProd KB failed"
      val () = check ("RWS WreathProd verifyConfluent", RwsMonoid.verifyConfluent bdg wrRws)
      val () = check ("RWS WreathProd numRules = 3", RwsMonoid.numRules wrRws = 3)
      val () = check ("RWS WreathProd order = 6", RwsMonoid.orderOpt bdg wrRws = MathError.Decided (SOME (inf 6)))

      (* 9. Recursive ordering: D_10 = <a, b | a^5 = 1, b^2 = 1, b*a = a^4*b> *)
      val recRaw = RwsMonoid.fromRelations (2, RwsMonoid.Recursive, [
        (vec [1, 1, 1, 1, 1], vec []),
        (vec [2, 2], vec []),
        (vec [2, 1], vec [1, 1, 1, 1, 2])
      ])
      val recRws =
        case RwsMonoid.knuthBendix bdg recRaw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "Recursive KB failed"
      val () = check ("RWS Recursive verifyConfluent", RwsMonoid.verifyConfluent bdg recRws)
      val () = check ("RWS Recursive numRules = 3", RwsMonoid.numRules recRws = 3)
      val () = check ("RWS Recursive order = 10", RwsMonoid.orderOpt bdg recRws = MathError.Decided (SOME (inf 10)))

      (* 10. Clean Undetermined termination under tight maxRewriteRules budget:
             B_3^+ monoid <a, b | aba = bab> diverges under ShortLex (b a^k b -> a b^k a). *)
      val divRaw = RwsMonoid.fromRelations (2, RwsMonoid.ShortLex, [(vec [1, 2, 1], vec [2, 1, 2])])
      val smallRulesBdg : RwsMonoid.budget = {
        math = MathBudget.default,
        maxCosets = 100, maxBacktrackNodes = 100, maxRewriteRules = 6,
        maxFsaStates = 100, maxSubgroups = 10, maxCompTreeDepth = 4
      }
      val () =
        case RwsMonoid.knuthBendix smallRulesBdg divRaw of
          MathError.Undetermined {partial, ...} =>
            (check ("RWS budget Undetermined non-confluent", not (RwsMonoid.isConfluent (#system partial)));
             check ("RWS budget partial rules <= maxRewriteRules",
                    RwsMonoid.numRules (#system partial) <= 6);
             check ("RWS budget processedPairs > 0", #processedPairs partial > 0))
        | MathError.Decided _ => check ("RWS diverging system must hit budget", false)

      (* 11. Trivial 0-generator monoid and 3-level WreathProd Heisenberg(3) monoid (order 27) *)
      val trivMon = RwsMonoid.fromRelations (0, RwsMonoid.ShortLex, [])
      val () = check ("RWS trivial confluent", RwsMonoid.isConfluent trivMon)
      val () = check ("RWS trivial order = 1", RwsMonoid.orderOpt bdg trivMon = MathError.Decided (SOME (inf 1)))
      val heisMonRaw = RwsMonoid.fromRelations (3, RwsMonoid.WreathProd (vec [0, 1, 2]), [
        (* gen 1 = z (level 0), gen 2 = y (level 1), gen 3 = x (level 2):
           x^3 = y^3 = z^3 = 1, y*z = z*y, x*z = z*x, x*y = y*x*z *)
        (vec [1, 1, 1], vec []),
        (vec [2, 2, 2], vec []),
        (vec [3, 3, 3], vec []),
        (vec [2, 1], vec [1, 2]),
        (vec [3, 1], vec [1, 3]),
        (vec [3, 2], vec [1, 2, 3])
      ])
      val heisMon =
        case RwsMonoid.knuthBendix bdg heisMonRaw of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "Heisenberg(3) WreathProd KB failed"
      val () = check ("RWS WreathProd 3-level verifyConfluent", RwsMonoid.verifyConfluent bdg heisMon)
      val () = check ("RWS WreathProd 3-level Heis(3) order = 27",
                      RwsMonoid.orderOpt bdg heisMon = MathError.Decided (SOME (inf 27)))
      val () =
        case RwsMonoid.orderOpt smallRulesBdg divRaw of
          MathError.Undetermined _ => check ("RWS orderOpt propagates Undetermined", true)
        | MathError.Decided _ => check ("RWS orderOpt propagates Undetermined", false)

      (* Domain & budget errors *)
      val () = checkRaisesKind ("RWS bad symbol", MathError.Domain, fn () =>
        RwsMonoid.fromRelations (2, RwsMonoid.ShortLex, [(vec [3], vec [])]))
      val () = checkRaisesKind ("RWS bad WtLex weight 0", MathError.Domain, fn () =>
        RwsMonoid.fromRelations (2, RwsMonoid.WtLex (vec [0, 1]), []))
      val () = checkRaisesKind ("RWS enum neg maxLen", MathError.Domain, fn () =>
        RwsMonoid.enumerateWords bdg (bicyc, ~1))
      val () = checkRaisesKind ("RWS enum budget overflow", MathError.Budget, fn () =>
        RwsMonoid.enumerateWords
          {math = MathBudget.default, maxCosets = 5, maxBacktrackNodes = 10,
           maxRewriteRules = 10, maxFsaStates = 10, maxSubgroups = 10, maxCompTreeDepth = 4}
          (bicyc, 5))
    in
      ()
    end

  fun main () : unit =
    let
      val c = Array.array (2, 0)
    in
      testPcCollector c;
      testFreeGroup c;
      testBraidGroup c;
      testRwsMonoid c;
      print ("PASS StandaloneGroupTest: "
             ^ Int.toString (Array.sub (c, 1)) ^ "/" ^ Int.toString (Array.sub (c, 0))
             ^ " checks PASSED\n")
    end
end

val () = StandaloneGroupTest.main ()
