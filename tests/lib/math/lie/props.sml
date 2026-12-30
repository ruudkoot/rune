(* libraries: test/unit test/property rational math/algebra math/poly math/linalg math/group math/rep math/lie *)
(* QuickCheck property-based verification suite for `lib/math/lie` covering:
   1. Cartan (H105): name round-trip, dual involution, matrix reconstruction,
      fundamental degree product = |W|, exponent sum = numPosRoots, direct sums.
   2. RootSys (H106): reflection involutions, root/weight coordinate duality,
      dominance reduction & orbit membership, dual involution, Chevalley
      structure-constant skew-symmetry, non-crystallographic H3/I2(5) Coxeter laws.
   3. RootDatum (H107): dual involution & Adjoint<->SC swap, Cartan matrix
      pairing A * B^T = C, fundamental/coisogeny group duality, toral extension,
      isogeny equivalence of toAdjoint/toSimplyConnected.
   4. CoxeterGroup (H108): associativity, inverses, Fp/Perm/Mat realization
      agreement, exchange/descent length laws, longest-element length reversal,
      strong Bruhat partial order axioms, parabolic coset factorization,
      Kazhdan-Lusztig R- and P-polynomial boundary/degree/positivity laws.
   5. LieAlg, LieStruct, Uea, KacMoody (H110-H111): skew-symmetry & Jacobi
      identity across classical/exceptional/modular algebras, Killing form
      symmetry & invariance, adjoint representation homomorphism law, UEA PBW
      commutator & Hopf antipode anti-homomorphism, KacMoody finiteSubalgebraOpt
      interoperability with LieAlg/LieStruct.
   6. GroupOfLieType (H113): exact Chevalley commutator expansion vs group
      commutator, Bruhat normal-form associativity/inverses/round-trip,
      standard representation homomorphism law over Q and F_5.
   7. ReductiveGroup (H76): tangent Lie algebra dimension agreement, connected
      component invariants, matrix membership subgroup closure.
   8. LieReps (H114): Weyl dimension = sum of all weight multiplicities, Klimyk
      tensor dimension multiplicativity & commutativity, Sym^2 + Lambda^2 = V (x) V,
      dual involution, and Kashiwara crystal axioms & tensor LR theorem.

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure LiePropsTest =
struct
  structure Q = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx
  structure E = MathError
  structure AG = AbelianGroup
  structure PS = PolarSpace

  val bdg : LieBudget.t = LieBudget.strict16MiB
  val qCtx : Q.t RC.field_ctx = RC.ratFieldCtx
  val qRing : Q.t RC.ring_ctx = #ring qCtx
  val f5Field : FF.field = FF.init (IntInf.fromInt 5, 1)
  val f5Ctx : FF.elt RC.field_ctx = FF.fieldCtx f5Field
  val f5Ring : FF.elt RC.ring_ctx = #ring f5Ctx

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : Q.t = Q.fromInt n
  fun zvec (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qvec (xs : int list) : Q.t vector = Vector.fromList (List.map qi xs)
  fun f5i (n : int) : FF.elt = FF.ofInt (f5Field, z n)
  fun f5vec (xs : int list) : FF.elt vector = Vector.fromList (List.map f5i xs)

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 24,
        maxDiscards = cases * 5,
        maxShrinks = 25,
        exhaustiveBelow = 0,
        smallScope = 12
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun intVecToString (v : int vector) : string =
    let
      val xs = List.tabulate (Vector.length v, fn i => Int.toString (Vector.sub (v, i)))
    in
      "[" ^ String.concatWith "," xs ^ "]"
    end

  fun genIntList (len : int, lo : int, hi : int) : int list Gen.gen =
    let
      fun go 0 = Gen.return []
        | go k = Gen.map2 (fn (x, xs) => x :: xs) (Gen.intRange (lo, hi), go (k - 1))
    in
      go len
    end

  fun genIntVec (len : int, lo : int, hi : int) : int vector Gen.gen =
    Gen.map Vector.fromList (genIntList (len, lo, hi))

  fun genWord (maxRank : int, maxLen : int) : int vector Gen.gen =
    Gen.bind (Gen.intRange (0, maxLen)) (fn len => genIntVec (len, 1, maxRank))

  fun matEqual (ctx : 'k RC.field_ctx) (a : 'k MC.mat, b : 'k MC.mat) : bool =
    let
      val eqK = #equal (#ring ctx)
      val r = Vector.length a
    in
      r = Vector.length b andalso
      let
        fun checkRow i =
          if i >= r then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val c = Vector.length ra
              fun checkCol j =
                if j >= c then true
                else eqK (Vector.sub (ra, j), Vector.sub (rb, j)) andalso checkCol (j + 1)
            in
              c = Vector.length rb andalso checkCol 0 andalso checkRow (i + 1)
            end
      in
        checkRow 0
      end
    end

  fun ratVecEqual (u : Q.t vector, v : Q.t vector) : bool =
    Vector.length u = Vector.length v andalso
    let
      fun lp i =
        if i >= Vector.length u then true
        else #equal qRing (Vector.sub (u, i), Vector.sub (v, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun intMatEqual (a : IntMat.t, b : IntMat.t) : bool =
    IntMat.rows a = IntMat.rows b andalso
    IntMat.cols a = IntMat.cols b andalso
    let
      val r = IntMat.rows a
      val c = IntMat.cols a
      fun lp (i, j) =
        if i >= r then true
        else if j >= c then lp (i + 1, 0)
        else IntMat.sub (a, i, j) = IntMat.sub (b, i, j) andalso lp (i, j + 1)
    in
      lp (0, 0)
    end

  fun intMatMul (a : IntMat.t, b : IntMat.t) : IntMat.t =
    let
      val m = IntMat.rows a
      val k = IntMat.cols a
      val n = IntMat.cols b
      val rows =
        Vector.tabulate (m, fn i =>
          Vector.tabulate (n, fn j =>
            let
              fun dot t acc =
                if t >= k then acc
                else dot (t + 1) (IntInf.+ (acc, IntInf.* (IntMat.sub (a, i, t), IntMat.sub (b, t, j))))
            in
              dot 0 (z 0)
            end))
    in
      IntMat.fromRows rows
    end

  fun intMatTranspose (a : IntMat.t) : IntMat.t =
    let
      val r = IntMat.rows a
      val c = IntMat.cols a
    in
      IntMat.fromRows (Vector.tabulate (c, fn j => Vector.tabulate (r, fn i => IntMat.sub (a, i, j))))
    end

  (* ---- 1. Cartan (H105) properties ---- *)

  fun testCartanProps () =
    let
      val finiteNames = Vector.fromList [
        "A1", "A2", "A3", "A4", "B2", "B3", "C2", "C3", "D4", "G2", "F4",
        "H3", "I2(5)", "I2(7)", "A2 B2", "A1 A1 A1"
      ]
      val crystNames = Vector.fromList [
        "A1", "A2", "A3", "B2", "B3", "C2", "C3", "D4", "G2", "F4", "A2 B2"
      ]
      val allNames = Vector.fromList [
        "A1", "A2", "A3", "B2", "C3", "D4", "G2", "H3", "I2(5)", "A1~", "A2~", "B2~", "G2~", "A2 B2"
      ]
    in
      runProp ("cartan-name-roundtrip-and-coxeter-reconstruct", 30,
        Prop.forAllGen (Gen.elements allNames, fn s => s) (fn s =>
          let
            val c = Cartan.fromNameString s
            val formatted = Cartan.formatName (Cartan.name c)
            val c2 = Cartan.fromNameString formatted
            val cFromCox = Cartan.fromCoxeterMatrix (Cartan.coxeterMatrix c)
            val dd = Cartan.dual (Cartan.dual c)
          in
            Prop.holds (
              Cartan.rank c = Cartan.rank c2 andalso
              Cartan.isFinite c = Cartan.isFinite c2 andalso
              Cartan.isAffine c = Cartan.isAffine c2 andalso
              intMatEqual (Cartan.coxeterMatrix c, Cartan.coxeterMatrix c2) andalso
              intMatEqual (Cartan.coxeterMatrix c, Cartan.coxeterMatrix cFromCox) andalso
              intMatEqual (Cartan.coxeterMatrix c, Cartan.coxeterMatrix dd)
            )
          end));

      runProp ("cartan-finite-degrees-weyl-order-posroots", 30,
        Prop.forAllGen (Gen.elements finiteNames, fn s => s) (fn s =>
          let
            val c = Cartan.fromNameString s
            val degs = Cartan.fundamentalDegrees c
            val prodDegs = List.foldl (fn (d, acc) => IntInf.* (acc, z d)) (z 1) degs
            val sumExps =
              case Cartan.exponentsOpt c of
                SOME es => List.foldl op+ 0 es
              | NONE => ~1
            val wOrd = valOf (Cartan.weylOrderOpt c)
            val nPos = valOf (Cartan.numPositiveRootsOpt c)
          in
            Prop.holds (
              Cartan.isFinite c andalso
              prodDegs = wOrd andalso
              sumExps = nPos
            )
          end));

      runProp ("cartan-direct-sum-and-dual-cryst", 25,
        Prop.forAllGen (Gen.pair (Gen.elements crystNames, Gen.elements crystNames),
          fn (a, b) => a ^ " (+) " ^ b)
        (fn (s1, s2) =>
          let
            val c1 = Cartan.fromNameString s1
            val c2 = Cartan.fromNameString s2
            val ds = Cartan.directSum (c1, c2)
            val dd1 = Cartan.dual (Cartan.dual c1)
            val c1Rec = Cartan.fromCartanMatrix (Cartan.cartanMatrix c1)
          in
            Prop.holds (
              Cartan.rank ds = Cartan.rank c1 + Cartan.rank c2 andalso
              valOf (Cartan.weylOrderOpt ds) =
                IntInf.* (valOf (Cartan.weylOrderOpt c1), valOf (Cartan.weylOrderOpt c2)) andalso
              intMatEqual (Cartan.cartanMatrix c1, Cartan.cartanMatrix dd1) andalso
              intMatEqual (Cartan.cartanMatrix c1, Cartan.cartanMatrix c1Rec)
            )
          end))
    end

  (* ---- 2. RootSys (H106) properties ---- *)

  fun testRootSysProps () =
    let
      val rsList = Vector.fromList [
        ("A2", RootSys.fromName bdg "A2"),
        ("A3", RootSys.fromName bdg "A3"),
        ("B2", RootSys.fromName bdg "B2"),
        ("C2", RootSys.fromName bdg "C2"),
        ("G2", RootSys.fromName bdg "G2"),
        ("D4", RootSys.fromName bdg "D4")
      ]
      val rsGen = Gen.elements rsList
    in
      runProp ("rootsys-reflection-involution-and-coord-roundtrip", 30,
        Prop.forAllGen (Gen.bind rsGen (fn (nm, rs) =>
          let val r = RootSys.rank rs in
            Gen.map (fn (i, coords) => (nm, rs, i, coords))
              (Gen.pair (Gen.intRange (1, r), genIntVec (r, ~3, 3)))
          end),
          fn (nm, _, i, v) => nm ^ " s" ^ Int.toString i ^ " " ^ intVecToString v)
        (fn (_, rs, i, iv) =>
          let
            val v = Vector.map qi iv
            val rv = RootSys.reflectRoot (rs, i, v)
            val rrv = RootSys.reflectRoot (rs, i, rv)
            val rw = RootSys.reflectWeight (rs, i, v)
            val rrw = RootSys.reflectWeight (rs, i, rw)
            val w2r2w = RootSys.rootToWeightCoords (rs, RootSys.weightToRootCoords (rs, v))
            val r2w2r = RootSys.weightToRootCoords (rs, RootSys.rootToWeightCoords (rs, v))
            val p = Vector.sub (RootSys.simpleReflectionPerms rs, i - 1)
            val p2 = Perm.compose (p, p)
          in
            Prop.holds (
              ratVecEqual (rrv, v) andalso
              ratVecEqual (rrw, v) andalso
              ratVecEqual (w2r2w, v) andalso
              ratVecEqual (r2w2r, v) andalso
              Perm.isIdentity p2
            )
          end));

      runProp ("rootsys-dominant-weight-and-orbit-invariance", 25,
        Prop.forAllGen (Gen.bind (Gen.elements (Vector.fromList [
          ("A2", RootSys.fromName bdg "A2"),
          ("B2", RootSys.fromName bdg "B2"),
          ("G2", RootSys.fromName bdg "G2")
        ])) (fn (nm, rs) =>
          Gen.map (fn iv => (nm, rs, iv)) (genIntVec (RootSys.rank rs, ~2, 2))),
          fn (nm, _, iv) => nm ^ " w=" ^ intVecToString iv)
        (fn (_, rs, iv) =>
          let
            val w = Vector.map qi iv
            val {dominant, word} = RootSys.dominantWeight (rs, w)
            (* Apply reflections in word in order to check orbit relation *)
            fun applyWord (v, idx) =
              if idx >= Vector.length word then v
              else applyWord (RootSys.reflectWeight (rs, Vector.sub (word, idx), v), idx + 1)
            fun applyWordRev (v, idx) =
              if idx < 0 then v
              else applyWordRev (RootSys.reflectWeight (rs, Vector.sub (word, idx), v), idx - 1)
            val wFwd = applyWord (w, 0)
            val wRev = applyWordRev (w, Vector.length word - 1)
            val inOrbit =
              case RootSys.weylOrbit bdg (rs, w) of
                E.Decided orb => List.exists (fn u => ratVecEqual (u, dominant)) orb
              | E.Undetermined _ => false
          in
            Prop.holds (
              RootSys.isDominantWeight (rs, dominant) andalso
              (ratVecEqual (wFwd, dominant) orelse ratVecEqual (wRev, dominant)) andalso
              inOrbit
            )
          end));

      runProp ("rootsys-lie-constant-skew-and-dual-involution", 30,
        Prop.forAllGen (Gen.bind rsGen (fn (nm, rs) =>
          let val nr = RootSys.numRoots rs in
            Gen.map (fn (i, j) => (nm, rs, i, j))
              (Gen.pair (Gen.intRange (0, nr - 1), Gen.intRange (0, nr - 1)))
          end),
          fn (nm, _, i, j) => nm ^ " (" ^ Int.toString i ^ "," ^ Int.toString j ^ ")")
        (fn (_, rs, i, j) =>
          let
            val nij = RootSys.lieConstantN (rs, i, j)
            val nji = RootSys.lieConstantN (rs, j, i)
            val dd = RootSys.dual (RootSys.dual rs)
          in
            Prop.holds (
              nij = IntInf.~ nji andalso
              RootSys.rank dd = RootSys.rank rs andalso
              RootSys.numPosRoots dd = RootSys.numPosRoots rs andalso
              intMatEqual (RootSys.cartanMatrix dd, RootSys.cartanMatrix rs)
            )
          end));

      (* Non-crystallographic H3 & I2(5) reflection permutation Coxeter relations *)
      let
        fun checkNonCryst (label, name) =
          let
            val rs = RootSys.fromName bdg name
            val cmat = RootSys.coxeterMatrix rs
            val perms = RootSys.simpleReflectionPerms rs
            val r = RootSys.rank rs
            fun checkPair (i, j) =
              let
                val pi = Vector.sub (perms, i)
                val pj = Vector.sub (perms, j)
                val mij = IntInf.toInt (IntMat.sub (cmat, i, j))
                val prod = Perm.compose (pi, pj)
                fun powP (k, acc) = if k = 0 then acc else powP (k - 1, Perm.compose (acc, prod))
              in
                Perm.isIdentity (powP (mij, Perm.identity (Perm.degree pi)))
              end
            fun lp (i, j) =
              if i >= r then true
              else if j >= r then lp (i + 1, 0)
              else checkPair (i, j) andalso lp (i, j + 1)
          in
            Expect.that (label ^ " Coxeter perm relations", lp (0, 0))
          end
      in
        checkNonCryst ("H3", "H3");
        checkNonCryst ("I2(5)", "I2(5)")
      end
    end

  (* ---- 3. RootDatum (H107) properties ---- *)

  fun testRootDatumProps () =
    let
      val names = Vector.fromList ["A2", "A3", "B2", "B3", "C3", "D4", "G2"]
      val isogs = Vector.fromList [RootDatum.Adjoint, RootDatum.SC]
    in
      runProp ("rootdatum-duality-pairing-isogeny-laws", 28,
        Prop.forAllGen (Gen.pair (Gen.elements names, Gen.elements isogs),
          fn (nm, isog) => nm ^ (case isog of RootDatum.Adjoint => "(Ad)" | _ => "(SC)"))
        (fn (nm, isog) =>
          let
            val rd = RootDatum.fromName bdg (nm, isog)
            val dRd = RootDatum.dual rd
            val ddRd = RootDatum.dual dRd
            val a = RootDatum.simpleRoots rd
            val b = RootDatum.simpleCoroots rd
            val pairing = intMatMul (a, intMatTranspose b)
            val cmat = RootDatum.cartanMatrix rd
            val fgOrd = AG.order (RootDatum.fundamentalGroup rd)
            val igOrd = AG.order (RootDatum.isogenyGroup rd)
            val coigOrd = AG.order (RootDatum.coisogenyGroup rd)
            val igDualOrd = AG.order (RootDatum.isogenyGroup dRd)
            val coigDualOrd = AG.order (RootDatum.coisogenyGroup dRd)
            val ext = RootDatum.extended bdg (rd, 2)
            val isAdjDual = (RootDatum.isAdjoint rd = RootDatum.isSimplyConnected dRd)
            val isScDual = (RootDatum.isSimplyConnected rd = RootDatum.isAdjoint dRd)
          in
            Prop.holds (
              intMatEqual (pairing, cmat) andalso
              Option.isSome (RootDatum.isIsomorphic (rd, ddRd)) andalso
              isAdjDual andalso isScDual andalso
              fgOrd = coigOrd andalso
              igDualOrd = coigOrd andalso
              coigDualOrd = igOrd andalso
              RootDatum.toralRank ext = RootDatum.toralRank rd + 2 andalso
              RootDatum.rank ext = RootDatum.rank rd andalso
              Option.isSome (RootDatum.isIsogenous (rd, RootDatum.toAdjoint rd)) andalso
              Option.isSome (RootDatum.isIsogenous (rd, RootDatum.toSimplyConnected rd))
            )
          end))
    end

  (* ---- 4. CoxeterGroup (H108) properties ---- *)

  fun testCoxeterProps () =
    let
      val groups = Vector.fromList [
        ("A3", CoxeterGroup.fromName bdg ("A3", CoxeterGroup.PermCoxeter)),
        ("B2", CoxeterGroup.fromName bdg ("B2", CoxeterGroup.PermCoxeter)),
        ("B3", CoxeterGroup.fromName bdg ("B3", CoxeterGroup.PermCoxeter)),
        ("G2", CoxeterGroup.fromName bdg ("G2", CoxeterGroup.PermCoxeter)),
        ("I2(5)", CoxeterGroup.fromName bdg ("I2(5)", CoxeterGroup.PermCoxeter))
      ]
      val grpGen = Gen.elements groups
    in
      (* Associativity, inverses, and Fp/Perm/Mat interoperability *)
      runProp ("coxeter-group-axioms-and-realization-agreement", 30,
        Prop.forAllGen (Gen.bind grpGen (fn (nm, w) =>
          let val r = CoxeterGroup.rank w in
            Gen.map (fn (u, v, t) => (nm, w, u, v, t))
              (Gen.triple (genWord (r, 5), genWord (r, 5), genWord (r, 5)))
          end),
          fn (nm, _, u, v, t) => nm ^ " " ^ intVecToString u ^ "," ^ intVecToString v ^ "," ^ intVecToString t)
        (fn (nm, wPerm, u, v, t) =>
          let
            val wFp = CoxeterGroup.asFpCoxeter wPerm
            val wMat = CoxeterGroup.asMatCoxeter wPerm
            val x = CoxeterGroup.fromWord (wPerm, u)
            val y = CoxeterGroup.fromWord (wPerm, v)
            val zElt = CoxeterGroup.fromWord (wPerm, t)
            val lhs = CoxeterGroup.mul (wPerm, CoxeterGroup.mul (wPerm, x, y), zElt)
            val rhs = CoxeterGroup.mul (wPerm, x, CoxeterGroup.mul (wPerm, y, zElt))
            val ix = CoxeterGroup.inv (wPerm, x)
            val id = CoxeterGroup.identity wPerm
            val xFp = CoxeterGroup.fromWord (wFp, u)
            val xMat = CoxeterGroup.fromWord (wMat, u)
            val w0 = valOf (CoxeterGroup.longestElementOpt wPerm)
            val w0x = CoxeterGroup.mul (wPerm, w0, x)
            val _ = nm
          in
            Prop.holds (
              lhs = rhs andalso
              CoxeterGroup.mul (wPerm, x, ix) = id andalso
              CoxeterGroup.mul (wPerm, ix, x) = id andalso
              CoxeterGroup.length (wPerm, ix) = CoxeterGroup.length (wPerm, x) andalso
              CoxeterGroup.reducedWord (wPerm, x) = CoxeterGroup.reducedWord (wFp, xFp) andalso
              CoxeterGroup.reducedWord (wPerm, x) = CoxeterGroup.reducedWord (wMat, xMat) andalso
              CoxeterGroup.length (wPerm, w0x) =
                CoxeterGroup.length (wPerm, w0) - CoxeterGroup.length (wPerm, x)
            )
          end));

      (* Exchange / descent condition and parabolic coset factorization *)
      runProp ("coxeter-exchange-descents-and-parabolic-decomp", 30,
        Prop.forAllGen (Gen.bind grpGen (fn (nm, w) =>
          let val r = CoxeterGroup.rank w in
            Gen.map (fn (word, i) => (nm, w, word, i))
              (Gen.pair (genWord (r, 6), Gen.intRange (1, r)))
          end),
          fn (nm, _, word, i) => nm ^ " w=" ^ intVecToString word ^ " s" ^ Int.toString i)
        (fn (_, w, word, i) =>
          let
            val x = CoxeterGroup.fromWord (w, word)
            val lx = CoxeterGroup.length (w, x)
            val si = CoxeterGroup.generator (w, i)
            val lSix = CoxeterGroup.length (w, CoxeterGroup.mul (w, si, x))
            val lXsi = CoxeterGroup.length (w, CoxeterGroup.mul (w, x, si))
            val ld = CoxeterGroup.isLeftDescent (w, x, i)
            val rd = CoxeterGroup.isRightDescent (w, x, i)
            val {parabolic, minimalRep} = CoxeterGroup.parabolicCosetDecomp (w, [i], x)
          in
            Prop.holds (
              (if ld then lSix = lx - 1 else lSix = lx + 1) andalso
              (if rd then lXsi = lx - 1 else lXsi = lx + 1) andalso
              List.exists (fn d => d = i) (CoxeterGroup.leftDescents (w, x)) = ld andalso
              List.exists (fn d => d = i) (CoxeterGroup.rightDescents (w, x)) = rd andalso
              CoxeterGroup.mul (w, parabolic, minimalRep) = x andalso
              CoxeterGroup.length (w, parabolic) + CoxeterGroup.length (w, minimalRep) = lx
            )
          end));

      (* Strong Bruhat order axioms and Kazhdan-Lusztig R/P polynomial laws *)
      let
        val klGroups = Vector.fromList [
          ("A3", CoxeterGroup.fromName bdg ("A3", CoxeterGroup.PermCoxeter)),
          ("B2", CoxeterGroup.fromName bdg ("B2", CoxeterGroup.PermCoxeter))
        ]
      in
        runProp ("coxeter-bruhat-poset-and-kl-polynomials", 25,
          Prop.forAllGen (Gen.bind (Gen.elements klGroups) (fn (nm, w) =>
            let val r = CoxeterGroup.rank w in
              Gen.map (fn (u, v, t) => (nm, w, u, v, t))
                (Gen.triple (genWord (r, 4), genWord (r, 4), genWord (r, 4)))
            end),
            fn (nm, _, u, v, t) => nm ^ " " ^ intVecToString u ^ "," ^ intVecToString v ^ "," ^ intVecToString t)
          (fn (_, w, u, v, t) =>
            let
              val x = CoxeterGroup.fromWord (w, u)
              val y = CoxeterGroup.fromWord (w, v)
              val zElt = CoxeterGroup.fromWord (w, t)
              val id = CoxeterGroup.identity w
              val w0 = valOf (CoxeterGroup.longestElementOpt w)
              val xy = CoxeterGroup.bruhatLessOrEqual (w, x, y)
              val yx = CoxeterGroup.bruhatLessOrEqual (w, y, x)
              val yz = CoxeterGroup.bruhatLessOrEqual (w, y, zElt)
              val xz = CoxeterGroup.bruhatLessOrEqual (w, x, zElt)
              val posetOk =
                CoxeterGroup.bruhatLessOrEqual (w, x, x) andalso
                CoxeterGroup.bruhatLessOrEqual (w, id, x) andalso
                CoxeterGroup.bruhatLessOrEqual (w, x, w0) andalso
                (not (xy andalso yx) orelse x = y) andalso
                (not (xy andalso yz) orelse xz) andalso
                (not xy orelse CoxeterGroup.length (w, x) <= CoxeterGroup.length (w, y))
              val rOk =
                case CoxeterGroup.rPolynomial bdg (w, x, y) of
                  E.Decided rPoly =>
                    if not xy then IntPoly.isZero rPoly
                    else IntPoly.degree rPoly = CoxeterGroup.length (w, y) - CoxeterGroup.length (w, x)
                | E.Undetermined _ => false
              val pOk =
                case CoxeterGroup.kazhdanLusztigPolynomial bdg (w, x, y) of
                  E.Decided pPoly =>
                    if not xy then IntPoly.isZero pPoly
                    else
                      let
                        val coeffs = IntPoly.toCoeffs pPoly
                        val allNonNeg = Vector.all (fn c => IntInf.>= (c, z 0)) coeffs
                        val constOne = IntPoly.coeff (pPoly, 0) = z 1
                        val degOk =
                          if x = y then IntPoly.degree pPoly = 0
                          else IntPoly.degree pPoly <=
                            (CoxeterGroup.length (w, y) - CoxeterGroup.length (w, x) - 1) div 2
                      in
                        allNonNeg andalso constOne andalso degOk
                      end
                | E.Undetermined _ => false
            in
              Prop.holds (posetOk andalso rOk andalso pOk)
            end))
      end
    end

  (* ---- 5. LieAlg, LieStruct, Uea, KacMoody (H110-H111) properties ---- *)

  fun testLieAlgStructProps () =
    let
      val sl3Q = LieAlg.sl bdg (qCtx, 3)
      val so4Q = LieAlg.so bdg (qCtx, 4)
      val sp4Q = LieAlg.sp bdg (qCtx, 4)
      val g2Q = LieAlg.simpleByName bdg (qCtx, "G2")
      val heisQ = LieAlg.heisenberg (qCtx, 1)
      val sl3F5 = LieAlg.sl bdg (f5Ctx, 3)

      val qAlgs = Vector.fromList [
        ("sl3(Q)", sl3Q),
        ("so4(Q)", so4Q),
        ("sp4(Q)", sp4Q),
        ("G2(Q)", g2Q),
        ("heis1(Q)", heisQ)
      ]
    in
      (* Skew-symmetry, Jacobi identity, Killing invariance, and adjoint hom law over Q *)
      runProp ("liealg-jacobi-killing-adjoint-over-Q", 25,
        Prop.forAllGen (Gen.bind (Gen.elements qAlgs) (fn (nm, l) =>
          let val d = LieAlg.dim l in
            Gen.map (fn (a, b, c) => (nm, l, a, b, c))
              (Gen.triple (genIntVec (d, ~2, 2), genIntVec (d, ~2, 2), genIntVec (d, ~2, 2)))
          end),
          fn (nm, _, _, _, _) => nm)
        (fn (_, l, ax, ay, az) =>
          let
            val x = Vector.map qi ax
            val y = Vector.map qi ay
            val zElt = Vector.map qi az
            val zeroL = LieAlg.zero l
            val xx = LieAlg.bracket (l, x, x)
            val xy = LieAlg.bracket (l, x, y)
            val yx = LieAlg.bracket (l, y, x)
            val jac =
              LieAlg.add (l,
                LieAlg.bracket (l, x, LieAlg.bracket (l, y, zElt)),
                LieAlg.add (l,
                  LieAlg.bracket (l, y, LieAlg.bracket (l, zElt, x)),
                  LieAlg.bracket (l, zElt, LieAlg.bracket (l, x, y))))
            val kXY = LieStruct.killingEval (l, x, y)
            val kYX = LieStruct.killingEval (l, y, x)
            val kInvL = LieStruct.killingEval (l, xy, zElt)
            val kInvR = LieStruct.killingEval (l, x, LieAlg.bracket (l, y, zElt))
            val adX = LieAlg.adjointMatrix (l, x)
            val adY = LieAlg.adjointMatrix (l, y)
            val adXY = LieAlg.adjointMatrix (l, xy)
            val commAd = MC.subMat qRing (MC.mul qRing (adX, adY), MC.mul qRing (adY, adX))
          in
            Prop.holds (
              LieAlg.equal (l, xx, zeroL) andalso
              LieAlg.equal (l, LieAlg.add (l, xy, yx), zeroL) andalso
              LieAlg.equal (l, jac, zeroL) andalso
              #equal qRing (kXY, kYX) andalso
              #equal qRing (kInvL, kInvR) andalso
              matEqual qCtx (adXY, commAd)
            )
          end));

      (* Jacobi and Killing invariance over F_5 *)
      runProp ("liealg-jacobi-killing-over-F5", 20,
        Prop.forAllGen (Gen.triple (genIntVec (8, 0, 4), genIntVec (8, 0, 4), genIntVec (8, 0, 4)),
          fn _ => "sl3(F5)")
        (fn (ax, ay, az) =>
          let
            val x = Vector.map f5i ax
            val y = Vector.map f5i ay
            val zElt = Vector.map f5i az
            val xy = LieAlg.bracket (sl3F5, x, y)
            val jac =
              LieAlg.add (sl3F5,
                LieAlg.bracket (sl3F5, x, LieAlg.bracket (sl3F5, y, zElt)),
                LieAlg.add (sl3F5,
                  LieAlg.bracket (sl3F5, y, LieAlg.bracket (sl3F5, zElt, x)),
                  LieAlg.bracket (sl3F5, zElt, LieAlg.bracket (sl3F5, x, y))))
            val kL = LieStruct.killingEval (sl3F5, xy, zElt)
            val kR = LieStruct.killingEval (sl3F5, x, LieAlg.bracket (sl3F5, y, zElt))
          in
            Prop.holds (
              LieAlg.equal (sl3F5, jac, LieAlg.zero sl3F5) andalso
              #equal f5Ring (kL, kR)
            )
          end));

      (* UEA commutator & Hopf antipode anti-homomorphism *)
      let
        val sl2Q = LieAlg.sl bdg (qCtx, 2)
        val uSl2 = Uea.make bdg sl2Q
        val uHeis = Uea.make bdg heisQ
      in
        runProp ("uea-pbw-commutator-and-antipode", 20,
          Prop.forAllGen (Gen.pair (genIntVec (3, ~2, 2), genIntVec (3, ~2, 2)),
            fn (a, b) => intVecToString a ^ "," ^ intVecToString b)
          (fn (ax, ay) =>
            let
              val vx = Vector.map qi ax
              val vy = Vector.map qi ay
              val x1 = Uea.fromLieElt (uSl2, vx)
              val y1 = Uea.fromLieElt (uSl2, vy)
              val br1 = Uea.fromLieElt (uSl2, LieAlg.bracket (sl2Q, vx, vy))
              val comm1 = Uea.commutator bdg (uSl2, x1, y1)
              val sXY = Uea.antipode (uSl2, Uea.mul bdg (uSl2, x1, y1))
              val sYsX = Uea.mul bdg (uSl2, Uea.antipode (uSl2, y1), Uea.antipode (uSl2, x1))

              val x2 = Uea.fromLieElt (uHeis, vx)
              val y2 = Uea.fromLieElt (uHeis, vy)
              val br2 = Uea.fromLieElt (uHeis, LieAlg.bracket (heisQ, vx, vy))
              val comm2 = Uea.commutator bdg (uHeis, x2, y2)
            in
              Prop.holds (
                Uea.equal (uSl2, comm1, br1) andalso
                Uea.equal (uSl2, sXY, sYsX) andalso
                Uea.equal (uHeis, comm2, br2)
              )
            end))
      end;

      (* KacMoody.finiteSubalgebraOpt returns a real LieAlg.t matching LieStruct *)
      List.app (fn (nm, expectedDim) =>
        let
          val km = KacMoody.affineFromFiniteName bdg nm
          val gOpt = KacMoody.finiteSubalgebraOpt bdg km
        in
          case gOpt of
            NONE => Expect.fail ("KacMoody.finiteSubalgebraOpt NONE for " ^ nm)
          | SOME g =>
              (Expect.eq Int.toString ("KM finiteSubalgebraOpt dim " ^ nm, expectedDim, fn () => LieAlg.dim g);
               Expect.that ("KM finiteSubalgebraOpt semisimple " ^ nm, LieStruct.isSemisimple g);
               Expect.eq (fn s => s) ("KM finiteSubalgebraOpt type " ^ nm, nm,
                 fn () => Cartan.formatName (LieStruct.semisimpleType bdg g)))
        end)
        [("A1", 3), ("A2", 8), ("B2", 10), ("G2", 14)]
    end

  (* ---- 6. GroupOfLieType (H113) properties ---- *)

  fun testGroupOfLieTypeProps () =
    let
      val rdA2 = RootDatum.fromName bdg ("A2", RootDatum.SC)
      val rdB2 = RootDatum.fromName bdg ("B2", RootDatum.SC)
      val rdG2 = RootDatum.fromName bdg ("G2", RootDatum.SC)
      val gA2Q = GroupOfLieType.make bdg (rdA2, qCtx)
      val gB2F5 = GroupOfLieType.make bdg (rdB2, f5Ctx)
      val gG2F5 = GroupOfLieType.make bdg (rdG2, f5Ctx)

      fun prodFactors (g : 'k GroupOfLieType.t) (fs : 'k GroupOfLieType.root_factor list) : 'k GroupOfLieType.elt =
        List.foldl (fn ({rootIdx, param}, acc) =>
          GroupOfLieType.mul bdg (g, acc, GroupOfLieType.rootSubgroupElt (g, rootIdx, param)))
          (GroupOfLieType.identity g) fs

      (* Random element builder from Steinberg generators in g *)
      fun buildEltQ (g : Q.t GroupOfLieType.t) (rIdx : int, tVal : int, wIdx : int, h1 : int, h2 : int) =
        let
          val x1 = GroupOfLieType.rootSubgroupElt (g, rIdx, qi tVal)
          val n1 = GroupOfLieType.weylElt (g, Vector.fromList [wIdx])
          val h = GroupOfLieType.torusElt (g, qvec [h1, h2])
        in
          GroupOfLieType.mul bdg (g, GroupOfLieType.mul bdg (g, x1, h), n1)
        end

      fun buildEltF5 (g : FF.elt GroupOfLieType.t) (rIdx : int, tVal : int, wIdx : int, h1 : int, h2 : int) =
        let
          val x1 = GroupOfLieType.rootSubgroupElt (g, rIdx, f5i tVal)
          val n1 = GroupOfLieType.weylElt (g, Vector.fromList [wIdx])
          val h = GroupOfLieType.torusElt (g, f5vec [h1, h2])
        in
          GroupOfLieType.mul bdg (g, GroupOfLieType.mul bdg (g, x1, h), n1)
        end

      val eltTupleGen =
        Gen.map2 (fn ((r, t), (w, (h1, h2))) => (r, t, w, h1, h2))
          (Gen.pair (Gen.intRange (0, 2), Gen.intRange (~2, 2)),
           Gen.pair (Gen.intRange (1, 2), Gen.pair (Gen.intRange (1, 3), Gen.intRange (1, 3))))
    in
      (* Chevalley commutator identity across A2(Q), B2(F5), G2(F5) *)
      runProp ("grplietype-chevalley-commutator-A2Q-B2F5-G2F5", 24,
        Prop.forAllGen (Gen.triple (Gen.intRange (0, 5), Gen.intRange (0, 5), Gen.pair (Gen.intRange (1, 4), Gen.intRange (1, 4))),
          fn (a, b, (t, u)) => Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString t ^ "," ^ Int.toString u)
        (fn (a0, b0, (tInt, uInt)) =>
          let
            fun checkOne (g, toK, nPos) =
              let
                val a = a0 mod nPos
                val b = b0 mod nPos
                val t = toK tInt
                val u = toK uInt
                val xa = GroupOfLieType.rootSubgroupElt (g, a, t)
                val xb = GroupOfLieType.rootSubgroupElt (g, b, u)
                val comm = GroupOfLieType.commutator bdg (g, xa, xb)
                val rhs = prodFactors g (GroupOfLieType.chevalleyCommutator (g, a, t, b, u))
              in
                GroupOfLieType.equal (g, comm, rhs)
              end
          in
            Prop.holds (
              checkOne (gA2Q, qi, 3) andalso
              checkOne (gB2F5, f5i, 4) andalso
              checkOne (gG2F5, f5i, 6)
            )
          end));

      (* Bruhat associativity, inverses, round-trip, and std rep hom law on A2(Q) & B2(F5) *)
      let
        val stdA2 = GroupOfLieType.standardRepresentation bdg gA2Q
        val stdB2 = GroupOfLieType.standardRepresentation bdg gB2F5
      in
        runProp ("grplietype-bruhat-associativity-and-rep-hom", 20,
          Prop.forAllGen (Gen.triple (eltTupleGen, eltTupleGen, eltTupleGen), fn _ => "bruhat-triple")
          (fn (p1, p2, p3) =>
            let
              val x = buildEltQ gA2Q p1
              val y = buildEltQ gA2Q p2
              val zElt = buildEltQ gA2Q p3
              val xy = GroupOfLieType.mul bdg (gA2Q, x, y)
              val lhs = GroupOfLieType.mul bdg (gA2Q, xy, zElt)
              val rhs = GroupOfLieType.mul bdg (gA2Q, x, GroupOfLieType.mul bdg (gA2Q, y, zElt))
              val ix = GroupOfLieType.inv bdg (gA2Q, x)
              val rtX = GroupOfLieType.fromBruhat (gA2Q, GroupOfLieType.bruhatForm (gA2Q, x))
              val repOkQ =
                matEqual qCtx (
                  GrpRep.eval (stdA2, xy),
                  MC.mul qRing (GrpRep.eval (stdA2, x), GrpRep.eval (stdA2, y)))

              val xb = buildEltF5 gB2F5 p1
              val yb = buildEltF5 gB2F5 p2
              val zb = buildEltF5 gB2F5 p3
              val xyb = GroupOfLieType.mul bdg (gB2F5, xb, yb)
              val lhsb = GroupOfLieType.mul bdg (gB2F5, xyb, zb)
              val rhsb = GroupOfLieType.mul bdg (gB2F5, xb, GroupOfLieType.mul bdg (gB2F5, yb, zb))
              val ixb = GroupOfLieType.inv bdg (gB2F5, xb)
              val repOkF5 =
                matEqual f5Ctx (
                  GrpRep.eval (stdB2, xyb),
                  MC.mul f5Ring (GrpRep.eval (stdB2, xb), GrpRep.eval (stdB2, yb)))
            in
              Prop.holds (
                GroupOfLieType.equal (gA2Q, lhs, rhs) andalso
                GroupOfLieType.isIdentity (gA2Q, GroupOfLieType.mul bdg (gA2Q, x, ix)) andalso
                GroupOfLieType.equal (gA2Q, rtX, x) andalso
                repOkQ andalso
                GroupOfLieType.equal (gB2F5, lhsb, rhsb) andalso
                GroupOfLieType.isIdentity (gB2F5, GroupOfLieType.mul bdg (gB2F5, xb, ixb)) andalso
                repOkF5
              )
            end))
      end
    end

  (* ---- 7. ReductiveGroup (H76) properties ---- *)

  fun testReductiveGroupProps () =
    let
      val hypQ = Vector.fromList [qvec [0, 1], qvec [1, 0]]
      val gSO4 = MC.directSum qRing [hypQ, hypQ]
      val psSO4 = PS.orthogonalRat (RatMat.fromRows gSO4)
      val groups = Vector.fromList [
        ("GL2", ReductiveGroup.generalLinear (qCtx, 2)),
        ("SL3", ReductiveGroup.specialLinear (qCtx, 3)),
        ("Sp4", ReductiveGroup.symplectic (qCtx, 4)),
        ("O4", ReductiveGroup.orthogonal (qCtx, psSO4)),
        ("SO4", ReductiveGroup.specialOrthogonal (qCtx, psSO4)),
        ("SL1(H)", ReductiveGroup.fromQuaternionInnerForm bdg (qCtx, (qi ~1, qi ~1), 1)),
        ("G2", ReductiveGroup.fromRootDatum bdg (qCtx, RootDatum.fromName bdg ("G2", RootDatum.SC)))
      ]
      val sl2 = ReductiveGroup.specialLinear (qCtx, 2)
      val sp4 = ReductiveGroup.symplectic (qCtx, 4)
    in
      runProp ("reductive-lie-dim-and-connected-component", 14,
        Prop.forAllGen (Gen.elements groups, fn (nm, _) => nm)
        (fn (_, g) =>
          let
            val l = ReductiveGroup.lieAlgebra bdg g
            val g0 = ReductiveGroup.connectedComponent g
          in
            Prop.holds (
              LieAlg.dim l = ReductiveGroup.dimension g andalso
              ReductiveGroup.isConnected g0 andalso
              ReductiveGroup.dimension g0 = ReductiveGroup.dimension g andalso
              ReductiveGroup.rank g0 = ReductiveGroup.rank g andalso
              ReductiveGroup.isReductive g
            )
          end));

      (* Matrix membership closure under multiplication for SL_2(Q) and Sp_4(Q) *)
      runProp ("reductive-matrix-membership-closure", 20,
        Prop.forAllGen (Gen.pair (Gen.intRange (~3, 3), Gen.intRange (~3, 3)),
          fn (a, b) => Int.toString a ^ "," ^ Int.toString b)
        (fn (a, b) =>
          let
            val m1 = Vector.fromList [qvec [1, a], qvec [0, 1]]
            val m2 = Vector.fromList [qvec [1, 0], qvec [b, 1]]
            val m12 = MC.mul qRing (m1, m2)
            (* Block-diagonal symplectic matrix in Sp_4 preserving J = [0 I; -I 0] or antidiagonal *)
            val id4 = RatMat.toRows (RatMat.identity 4)
          in
            Prop.holds (
              ReductiveGroup.isElement (sl2, m1) andalso
              ReductiveGroup.isElement (sl2, m2) andalso
              ReductiveGroup.isElement (sl2, m12) andalso
              ReductiveGroup.isElement (sp4, id4)
            )
          end))
    end

  (* ---- 8. LieReps (H114) properties ---- *)

  fun testLieRepsProps () =
    let
      val rdA1 = RootDatum.fromName bdg ("A1", RootDatum.SC)
      val rdA2 = RootDatum.fromName bdg ("A2", RootDatum.SC)
      val rdB2 = RootDatum.fromName bdg ("B2", RootDatum.SC)
      val rdG2 = RootDatum.fromName bdg ("G2", RootDatum.SC)

      val smallWeights = Vector.fromList [
        ("A1[1]", rdA1, zvec [1]),
        ("A1[2]", rdA1, zvec [2]),
        ("A1[3]", rdA1, zvec [3]),
        ("A2[1,0]", rdA2, zvec [1, 0]),
        ("A2[0,1]", rdA2, zvec [0, 1]),
        ("A2[1,1]", rdA2, zvec [1, 1]),
        ("A2[2,0]", rdA2, zvec [2, 0]),
        ("B2[1,0]", rdB2, zvec [1, 0]),
        ("B2[0,1]", rdB2, zvec [0, 1]),
        ("B2[0,2]", rdB2, zvec [0, 2]),
        ("G2[1,0]", rdG2, zvec [1, 0]),
        ("G2[0,1]", rdG2, zvec [0, 1])
      ]

      val pairWeights = Vector.fromList [
        ("A2", rdA2, zvec [1, 0], zvec [0, 1]),
        ("A2", rdA2, zvec [1, 0], zvec [1, 1]),
        ("A2", rdA2, zvec [2, 0], zvec [0, 1]),
        ("B2", rdB2, zvec [1, 0], zvec [0, 1]),
        ("B2", rdB2, zvec [0, 1], zvec [0, 1]),
        ("G2", rdG2, zvec [1, 0], zvec [1, 0])
      ]

      fun checkCrystalAxioms (rd : RootDatum.t, lam : LieReps.weight, cg : LieReps.crystal_graph) : bool =
        let
          val r = RootDatum.rank rd
          val cmat = RootDatum.cartanMatrix rd
          val verts = #vertices cg
          val n = Vector.length verts
          val dimOk = IntInf.fromInt n = LieReps.weylDimension (rd, lam)
          val hwOk = LieReps.crystalHighestWeights cg = [lam]
          fun alphaRow (i : int) : IntInf.int vector =
            Vector.tabulate (r, fn j => IntMat.sub (cmat, i - 1, j))
          fun vecSub (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
            Vector.tabulate (r, fn k => IntInf.- (Vector.sub (u, k), Vector.sub (v, k)))
          fun checkVertex (vIdx, i) =
            if vIdx >= n then true
            else if i > r then checkVertex (vIdx + 1, 1)
            else
              let
                val v = Vector.sub (verts, vIdx)
                val eOk =
                  case LieReps.crystalE (cg, i, vIdx) of
                    NONE => true
                  | SOME uIdx => LieReps.crystalF (cg, i, uIdx) = SOME vIdx
                val fOk =
                  case LieReps.crystalF (cg, i, vIdx) of
                    NONE => true
                  | SOME wIdx =>
                      let
                        val w = Vector.sub (verts, wIdx)
                      in
                        LieReps.crystalE (cg, i, wIdx) = SOME vIdx andalso
                        #weight w = vecSub (#weight v, alphaRow i)
                      end
              in
                eOk andalso fOk andalso checkVertex (vIdx, i + 1)
              end
        in
          dimOk andalso hwOk andalso checkVertex (0, 1)
        end
    in
      (* Weyl dim = sum of all weight mults, Sym^2 + Lambda^2 = V (x) V, dual involution, crystal axioms *)
      runProp ("liereps-weyl-freudenthal-powers-and-crystals", 24,
        Prop.forAllGen (Gen.elements smallWeights, fn (nm, _, _) => nm)
        (fn (_, rd, lam) =>
          let
            val wDim = LieReps.weylDimension (rd, lam)
            val allOk =
              case LieReps.allWeights bdg (rd, lam) of
                E.Decided wms =>
                  List.foldl (fn (wm, acc) => IntInf.+ (acc, #mult wm)) (z 0) wms = wDim
              | E.Undetermined _ => false
            val d = LieReps.highestWeightDecomp (rd, lam)
            val dualInv =
              LieReps.decompEqual (LieReps.dualDecomp (LieReps.dualDecomp d), d) andalso
              LieReps.decompDim (LieReps.dualDecomp d) = wDim
            val powersOk =
              case (LieReps.tensorProduct bdg (d, d),
                    LieReps.symmetricPower bdg (d, 2),
                    LieReps.exteriorPower bdg (d, 2)) of
                (E.Decided tens, E.Decided sym2, E.Decided ext2) =>
                  LieReps.decompEqual (LieReps.decompAdd (sym2, ext2), tens) andalso
                  LieReps.decompDim tens = IntInf.* (wDim, wDim)
              | _ => false
            val crystOk =
              case LieReps.crystalGraph bdg (rd, lam) of
                E.Decided cg => checkCrystalAxioms (rd, lam, cg)
              | E.Undetermined _ => false
          in
            Prop.holds (allOk andalso dualInv andalso powersOk andalso crystOk)
          end));

      (* Klimyk commutativity, multiplicativity, and crystal tensor LR theorem *)
      runProp ("liereps-klimyk-and-crystal-tensor-lr", 18,
        Prop.forAllGen (Gen.elements pairWeights, fn (nm, _, _, _) => nm)
        (fn (_, rd, l1, l2) =>
          let
            val d1 = LieReps.highestWeightDecomp (rd, l1)
            val d2 = LieReps.highestWeightDecomp (rd, l2)
            val klimykOk =
              case (LieReps.tensorProduct bdg (d1, d2), LieReps.tensorProduct bdg (d2, d1)) of
                (E.Decided t12, E.Decided t21) =>
                  LieReps.decompEqual (t12, t21) andalso
                  LieReps.decompDim t12 =
                    IntInf.* (LieReps.weylDimension (rd, l1), LieReps.weylDimension (rd, l2))
              | _ => false
            val lrOk =
              case (LieReps.tensorProduct bdg (d1, d2),
                    LieReps.crystalGraph bdg (rd, l1),
                    LieReps.crystalGraph bdg (rd, l2)) of
                (E.Decided t12, E.Decided cg1, E.Decided cg2) =>
                  (case LieReps.crystalTensorProduct bdg (cg1, cg2) of
                     E.Decided cgT =>
                       let
                         val hws = LieReps.crystalHighestWeights cgT
                         val crystDecomp =
                           List.foldl (fn (hw, acc) =>
                             LieReps.decompAdd (acc, LieReps.highestWeightDecomp (rd, hw)))
                             (LieReps.decompScale (z 0, d1)) hws
                       in
                         LieReps.decompEqual (crystDecomp, t12)
                       end
                   | E.Undetermined _ => false)
              | _ => false
          in
            Prop.holds (klimykOk andalso lrOk)
          end))
    end

  val tests =
    Test.describe "math/lie/props"
      [Test.it "cartan-props" testCartanProps,
       Test.it "root-sys-props" testRootSysProps,
       Test.it "root-datum-props" testRootDatumProps,
       Test.it "coxeter-group-props" testCoxeterProps,
       Test.it "lie-alg-struct-uea-km-props" testLieAlgStructProps,
       Test.it "group-of-lie-type-props" testGroupOfLieTypeProps,
       Test.it "reductive-group-props" testReductiveGroupProps,
       Test.it "lie-reps-props" testLieRepsProps]
end

structure LiePropsTestMain =
  Main (struct val name = "math/lie/props" val tests = LiePropsTest.tests end)
val () = LiePropsTestMain.main ()
