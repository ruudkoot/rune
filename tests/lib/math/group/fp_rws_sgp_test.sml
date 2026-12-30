(* libraries: collections random rational logic/rewrite math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Comprehensive mathematical self-verifier, GAP 4.12.1 cross-checks, and
   16 MiB heap bomb tests for Pillar 1 Milestones P1.M5a & P1.M6b:
   FpGroup (H79-H80), ToddCoxeter (H80), RwsGroup (H83), AutoHypGroup (H84),
   and FpSemigroup (H86). *)

structure FpRwsSgpTest =
struct
  type counters = int array

  fun check (c : counters) (name : string, cond : bool) : unit =
    (Array.update (c, 0, Array.sub (c, 0) + 1);
     if cond then Array.update (c, 1, Array.sub (c, 1) + 1)
     else raise Fail ("FAIL: " ^ name))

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

  val bdg : GroupBudget.t = GroupBudget.strict16MiB

  fun vec (xs : int list) : int vector = Vector.fromList xs
  fun inf (n : int) : IntInf.int = IntInf.fromInt n
  fun infVec (xs : int list) : IntInf.int vector = Vector.fromList (List.map inf xs)

  fun mkWord (fg : FreeGroup.t, xs : int list) : FreeGroup.word =
    FreeGroup.fromRaw (fg, vec xs)

  fun powW (w : FreeGroup.word, k : int) : FreeGroup.word =
    FreeGroup.pow (w, inf k)

  (* Standard von Dyck presentations <a, b | a^p, b^q, (a*b)^r> *)
  fun vonDyck (p : int, q : int, r : int) : FpGroup.t =
    let
      val fg = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (fg, 1)
      val b = FreeGroup.generator (fg, 2)
    in
      FpGroup.make (fg, [powW (a, p), powW (b, q), powW (FreeGroup.mul (a, b), r)])
    end

  (* =====================================================================
     1. FpGroup (H79-H80) tests
     ===================================================================== *)

  fun testFpGroup (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x

      (* Von Dyck groups & PSL(2, 7) *)
      val a4 = vonDyck (2, 3, 3)
      val s4 = vonDyck (2, 3, 4)
      val a5 = vonDyck (2, 3, 5)
      val fg2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (fg2, 1)
      val b = FreeGroup.generator (fg2, 2)
      val psl27 =
        FpGroup.make (fg2, [
          powW (a, 2),
          powW (b, 3),
          powW (FreeGroup.mul (a, b), 7),
          powW (FreeGroup.mul (FreeGroup.mul (a, b), FreeGroup.mul (a, FreeGroup.inv b)), 4)
        ])

      val () = check ("FpGroup numGenerators A4", FpGroup.numGenerators a4 = 2)
      val () = check ("FpGroup relators count A4", List.length (FpGroup.relators a4) = 3)
      val () = check ("FpGroup generators count A4", List.length (FpGroup.generators a4) = 2)
      val () = check ("FpGroup toString non-empty", String.size (FpGroup.toString a4) > 0)

      (* Orders verified against GAP 4.12.1 *)
      val () = check ("FpGroup order A4 = 12", FpGroup.order bdg a4 = MathError.Decided (inf 12))
      val () = check ("FpGroup order S4 = 24", FpGroup.order bdg s4 = MathError.Decided (inf 24))
      val () = check ("FpGroup order A5 = 60", FpGroup.order bdg a5 = MathError.Decided (inf 60))
      val () = check ("FpGroup order PSL(2,7) = 168", FpGroup.order bdg psl27 = MathError.Decided (inf 168))

      (* fromRelators & fromEquations *)
      val d4Raw = FpGroup.fromRelators (2, [vec [1, 1, 1, 1], vec [2, 2], vec [1, 2, 1, 2]])
      val () = check ("FpGroup fromRelators D4 order = 8",
                      FpGroup.order bdg d4Raw = MathError.Decided (inf 8))
      val s3Eq = FpGroup.fromEquations (fg2, [
        (powW (a, 2), FreeGroup.identity fg2),
        (powW (b, 3), FreeGroup.identity fg2),
        (FreeGroup.mul (a, b), FreeGroup.mul (FreeGroup.inv b, a))
      ])
      val () = check ("FpGroup fromEquations S3 order = 6",
                      FpGroup.order bdg s3Eq = MathError.Decided (inf 6))

      (* Abelian invariants verified against GAP 4.12.1 *)
      val abA4 = FpGroup.abelianInvariants a4
      val () = check ("FpGroup abInv A4 freeRank = 0", AbelianGroup.freeRank abA4 = 0)
      val () = check ("FpGroup abInv A4 = [3]", AbelianGroup.invariants abA4 = [inf 3])
      val abS4 = FpGroup.abelianInvariants s4
      val () = check ("FpGroup abInv S4 = [2]", AbelianGroup.invariants abS4 = [inf 2])
      val abA5 = FpGroup.abelianInvariants a5
      val () = check ("FpGroup abInv A5 trivial",
                      AbelianGroup.freeRank abA5 = 0 andalso List.null (AbelianGroup.invariants abA5))
      val z2 = FpGroup.make (fg2, [FreeGroup.commutator (a, b)])
      val abZ2 = FpGroup.abelianInvariants z2
      val () = check ("FpGroup abInv Z^2 freeRank = 2",
                      AbelianGroup.freeRank abZ2 = 2 andalso List.null (AbelianGroup.invariants abZ2))
      val c6xc4 = FpGroup.make (fg2, [powW (a, 6), powW (b, 4), FreeGroup.commutator (a, b)])
      val abMix = FpGroup.abelianInvariants c6xc4
      val () = check ("FpGroup abInv C6xC4 invariants = [2, 12]",
                      AbelianGroup.invariants abMix = [inf 2, inf 12])
      val () = check ("FpGroup abInv C6xC4 primary = [2, 3, 4]",
                      AbelianGroup.primaryInvariants abMix = [inf 2, inf 3, inf 4])

      (* addGenerator, addRelators, quotient, directProduct, freeProduct *)
      val s4WithC = FpGroup.addGenerator (s4, "c", FreeGroup.mul (a, b))
      val () = check ("FpGroup addGenerator rank = 3", FpGroup.numGenerators s4WithC = 3)
      val () = check ("FpGroup addGenerator preserves order 24",
                      FpGroup.order bdg s4WithC = MathError.Decided (inf 24))
      val s4Quot = FpGroup.quotient (s4, [powW (FreeGroup.mul (a, b), 2)])
      val () = check ("FpGroup quotient S4 / <<(ab)^2>> -> S3 order 6",
                      FpGroup.order bdg (#quot s4Quot) = MathError.Decided (inf 6))
      val () = check ("FpGroup quotient hom applies cleanly",
                      MathMap.applyHom (#hom s4Quot, a) = a)
      val s4AddRel = FpGroup.addRelators (s4, [powW (FreeGroup.mul (a, b), 2)])
      val () = check ("FpGroup addRelators S4 + (ab)^2 -> S3 order 6",
                      FpGroup.order bdg s4AddRel = MathError.Decided (inf 6))
      val c2 = FpGroup.fromRelators (1, [vec [1, 1]])
      val c3 = FpGroup.fromRelators (1, [vec [1, 1, 1]])
      val c2xc3 = FpGroup.directProduct (c2, c3)
      val () = check ("FpGroup directProduct C2 x C3 order = 6",
                      FpGroup.order bdg c2xc3 = MathError.Decided (inf 6))
      val () = check ("FpGroup directProduct C2 x C3 abInv = [6]",
                      AbelianGroup.invariants (FpGroup.abelianInvariants c2xc3) = [inf 6])
      val c2Disj = FpGroup.make (FreeGroup.makeNamed ["p"], [powW (FreeGroup.generator (FreeGroup.makeNamed ["p"], 1), 2)])
      val c3Disj = FpGroup.make (FreeGroup.makeNamed ["q"], [powW (FreeGroup.generator (FreeGroup.makeNamed ["q"], 1), 3)])
      val dpDisj = FpGroup.directProduct (c2Disj, c3Disj)
      val () = check ("FpGroup directProduct disjoint names preserves names & order 6",
                      FpGroup.order bdg dpDisj = MathError.Decided (inf 6)
                      andalso FreeGroup.generatorNames (FpGroup.freeGroup dpDisj) = Vector.fromList ["p", "q"])
      val c2freeC2 = FpGroup.freeProduct (c2, c2)
      val () = check ("FpGroup freeProduct C2 * C2 abInv = [2, 2]",
                      AbelianGroup.invariants (FpGroup.abelianInvariants c2freeC2) = [inf 2, inf 2])
      val simp0 = FpGroup.simplify bdg (FpGroup.fromRelators (0, []))
      val () = check ("FpGroup simplify 0-gen stays 0-gen", FpGroup.numGenerators (#group simp0) = 0)
      val simpF2 = FpGroup.simplify bdg (FpGroup.make (fg2, []))
      val () = check ("FpGroup simplify F2 stays rank 2",
                      FpGroup.numGenerators (#group simpF2) = 2 andalso List.null (FpGroup.relators (#group simpF2)))

      (* Tietze simplification with exact word translations *)
      val fg3 = FreeGroup.makeNamed ["x", "y", "z"]
      val gx = FreeGroup.generator (fg3, 1)
      val gy = FreeGroup.generator (fg3, 2)
      val gz = FreeGroup.generator (fg3, 3)
      val trivRedundant =
        FpGroup.make (fg3, [
          FreeGroup.mul (gx, FreeGroup.inv (powW (gy, 2))),
          FreeGroup.mul (gy, FreeGroup.inv (powW (gz, 3))),
          gz
        ])
      val simpTriv = FpGroup.simplify bdg trivRedundant
      val () = check ("FpGroup simplify redundant trivial -> 0 gens",
                      FpGroup.numGenerators (#group simpTriv) = 0)
      val () = check ("FpGroup simplify forward maps x -> 1",
                      FreeGroup.isIdentity (#forward simpTriv gx))

      val simpS4C = FpGroup.simplify bdg s4WithC
      val () = check ("FpGroup simplify S4+c shrinks gens <= 2",
                      FpGroup.numGenerators (#group simpS4C) <= 2)
      val () = check ("FpGroup simplify S4+c preserves order 24",
                      FpGroup.order bdg (#group simpS4C) = MathError.Decided (inf 24))
      val () =
        case (FpGroup.toPermGroup bdg s4WithC, FpGroup.toPermGroup bdg (#group simpS4C)) of
          (MathError.Decided pOrig, MathError.Decided pSimp) =>
            let
              val fgOrig = FpGroup.freeGroup s4WithC
              val g1 = FreeGroup.generator (fgOrig, 1)
              val g2 = FreeGroup.generator (fgOrig, 2)
              val g3 = FreeGroup.generator (fgOrig, 3)
              val sample = [g1, g2, g3, FreeGroup.mul (g1, g2), FreeGroup.mul (g2, g3)]
              fun checkRoundTrip w =
                let
                  val wBack = (#backward simpS4C) ((#forward simpS4C) w)
                  val img1 = MathMap.applyHom (#hom pOrig, w)
                  val img2 = MathMap.applyHom (#hom pOrig, wBack)
                in
                  img1 = img2
                end
            in
              check ("FpGroup simplify S4+c PermGroup order 24",
                     PermGroup.order (#group pOrig) = inf 24
                     andalso PermGroup.order (#group pSimp) = inf 24);
              check ("FpGroup simplify backward(forward(w)) = w in S4",
                     List.all checkRoundTrip sample);
              check ("FpGroup toPermGroup preimage section holds",
                     List.all (fn w =>
                       let
                         val p = MathMap.applyHom (#hom pOrig, w)
                       in
                         case MathMap.preimageHom (#hom pOrig, p) of
                           SOME wPre => MathMap.applyHom (#hom pOrig, wPre) = p
                         | NONE => false
                       end) sample)
            end
        | _ => check ("FpGroup toPermGroup S4+c succeeded", false)

      (* Reidemeister-Schreier on index-2 subgroup A4 <= S4 *)
      val subGensA4 = [b, FreeGroup.conjugate (b, a)]
      val () =
        case FpGroup.rewriteSubgroup bdg (s4, subGensA4) of
          MathError.Undetermined _ => check ("FpGroup RS A4 <= S4 decided", false)
        | MathError.Decided rs =>
            let
              val h = #group rs
              val () = check ("FpGroup RS A4 <= S4 order = 12",
                              FpGroup.order bdg h = MathError.Decided (inf 12))
              val () = check ("FpGroup RS A4 <= S4 abInv = [3]",
                              AbelianGroup.invariants (FpGroup.abelianInvariants h) = [inf 3])
              val hPerm =
                case FpGroup.toPermGroup bdg h of
                  MathError.Decided x => x
                | MathError.Undetermined _ => raise Fail "A4 RS perm failed"
              val s4Perm =
                case FpGroup.toPermGroup bdg s4 of
                  MathError.Decided x => x
                | MathError.Undetermined _ => raise Fail "S4 perm failed"
              val w1 = b
              val w2 = FreeGroup.conjugate (b, a)
              val w3 = FreeGroup.mul (w1, w2)
              val () =
                List.app (fn w =>
                  let
                    val u = (#forward rs) w
                    val wBack = (#backward rs) u
                  in
                    check ("FpGroup RS A4 backward(forward(w)) = w in S4",
                           MathMap.applyHom (#hom s4Perm, w) = MathMap.applyHom (#hom s4Perm, wBack));
                    check ("FpGroup RS A4 forward(backward(u)) = u in H",
                           MathMap.applyHom (#hom hPerm, u) = MathMap.applyHom (#hom hPerm, (#forward rs) wBack))
                  end) [w1, w2, w3]
              (* Element outside A4 (generator a is odd) must raise Domain in forward *)
              val () = checkRaisesKind ("FpGroup RS forward outside subgroup", MathError.Domain, fn () =>
                (#forward rs) a)
            in
              ()
            end

      (* Reidemeister-Schreier on index-3 normal subgroup of F2 -> F4 (abInv Z^4) *)
      val f2 = FpGroup.make (fg2, [])
      val subGensF4 = [
        powW (a, 3),
        b,
        FreeGroup.conjugate (b, a),
        FreeGroup.conjugate (b, powW (a, 2))
      ]
      val () =
        case FpGroup.rewriteSubgroup bdg (f2, subGensF4) of
          MathError.Undetermined _ => check ("FpGroup RS F4 <= F2 decided", false)
        | MathError.Decided rs =>
            let
              val h = #group rs
              val abH = FpGroup.abelianInvariants h
              val () = check ("FpGroup RS F4 <= F2 abInv freeRank = 4",
                              AbelianGroup.freeRank abH = 4 andalso List.null (AbelianGroup.invariants abH))
              val () = check ("FpGroup RS F4 exact word round-trip in F2",
                              List.all (fn w => (#backward rs) ((#forward rs) w) = w) subGensF4)
            in
              ()
            end

      (* Reidemeister-Schreier on non-normal index-3 subgroup D4 <= S4:
         With a=(1 2), b=(2 3 4), a*b=(1 3 4 2) and b*a*b^-1=(1 4), generating D4 of order 8 (index 3)! *)
      val subGensD4 = [FreeGroup.mul (a, b), FreeGroup.conjugate (a, FreeGroup.inv b)]
      val () =
        case FpGroup.rewriteSubgroup bdg (s4, subGensD4) of
          MathError.Undetermined _ => check ("FpGroup RS non-normal D4 <= S4 decided", false)
        | MathError.Decided rs =>
            let
              val h = #group rs
              val abH = FpGroup.abelianInvariants h
              val () = check ("FpGroup RS non-normal D4 <= S4 order = 8",
                              FpGroup.order bdg h = MathError.Decided (inf 8))
              val () = check ("FpGroup RS non-normal D4 <= S4 abInv = [2, 2]",
                              AbelianGroup.freeRank abH = 0 andalso AbelianGroup.invariants abH = [inf 2, inf 2])
            in
              ()
            end

      (* Infinite-index subgroup <a> <= F2 must return Undetermined cleanly *)
      val tinyRsBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 200,
        maxBacktrackNodes = 256,
        maxRewriteRules = 64,
        maxFsaStates = 64,
        maxSubgroups = 32,
        maxCompTreeDepth = 8
      }
      val () =
        case FpGroup.rewriteSubgroup tinyRsBdg (f2, [a]) of
          MathError.Undetermined {partial, ...} =>
            check ("FpGroup RS infinite index Undetermined <= 200", partial <= 200)
        | MathError.Decided _ => check ("FpGroup RS infinite index Undetermined", false)

      (* isTrivial tests *)
      val triv0 = FpGroup.fromRelators (0, [])
      val () = check ("FpGroup isTrivial 0-gen = true",
                      FpGroup.isTrivial bdg triv0 = MathError.Decided true)
      val trivNonObv =
        FpGroup.make (fg2, [
          FreeGroup.mul (powW (a, 2), powW (b, ~3)),
          FreeGroup.mul (powW (a, 3), powW (b, ~4))
        ])
      val () = check ("FpGroup isTrivial <a,b|a^2=b^3,a^3=b^4> = true",
                      FpGroup.isTrivial bdg trivNonObv = MathError.Decided true)
      val triv3 =
        FpGroup.make (fg2, [
          FreeGroup.mul (FreeGroup.conjugate (b, FreeGroup.inv a), powW (b, ~2)),
          mkWord (fg2, [1, 1, ~2, ~1, ~2])
        ])
      val () = check ("FpGroup isTrivial <a,b|aba^-1=b^2,a^2b^-1a^-1b^-1> = true",
                      FpGroup.isTrivial bdg triv3 = MathError.Decided true)
      val () = check ("FpGroup isTrivial Z^2 = false (abelianization)",
                      FpGroup.isTrivial bdg z2 = MathError.Decided false)
      val () = check ("FpGroup isTrivial A5 (perfect!) = false",
                      FpGroup.isTrivial bdg a5 = MathError.Decided false)

      (* 16 MiB bomb: infinite Coxeter (2,3,7) hits maxCosets cleanly *)
      val cox237 = vonDyck (2, 3, 7)
      val smallBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 1000,
        maxBacktrackNodes = 4096,
        maxRewriteRules = 256,
        maxFsaStates = 1024,
        maxSubgroups = 128,
        maxCompTreeDepth = 16
      }
      val () =
        case FpGroup.order smallBdg cox237 of
          MathError.Undetermined {partial, ...} =>
            check ("FpGroup bomb (2,3,7) Undetermined <= 1000", partial <= 1000)
        | MathError.Decided _ => check ("FpGroup bomb (2,3,7) Undetermined", false)

      (* Domain checks *)
      val () = checkRaisesKind ("FpGroup neg gens", MathError.Domain, fn () =>
        FpGroup.fromRelators (~1, []))
      val () = checkRaisesKind ("FpGroup bad letter", MathError.Domain, fn () =>
        FpGroup.fromRelators (2, [vec [3]]))
    in
      ()
    end

  (* =====================================================================
     2. ToddCoxeter (H80) tests
     ===================================================================== *)

  fun testToddCoxeter (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x

      val a4 = vonDyck (2, 3, 3)
      val s4 = vonDyck (2, 3, 4)
      val a5 = vonDyck (2, 3, 5)
      val fg2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (fg2, 1)
      val b = FreeGroup.generator (fg2, 2)
      val psl27 =
        FpGroup.make (fg2, [
          powW (a, 2),
          powW (b, 3),
          powW (FreeGroup.mul (a, b), 7),
          powW (FreeGroup.mul (FreeGroup.mul (a, b), FreeGroup.mul (a, FreeGroup.inv b)), 4)
        ])

      fun checkAllStrategies (tag : string, g : FpGroup.t, expectedOrder : int) : unit =
        let
          fun run st =
            case ToddCoxeter.enumerate bdg {strategy = st, standardize = true} (g, []) of
              MathError.Decided tbl => tbl
            | MathError.Undetermined {reason, ...} =>
                raise Fail (tag ^ " unexpectedly Undetermined: " ^ reason)
          val tHlt = run ToddCoxeter.Hlt
          val tFel = run ToddCoxeter.Felsch
          val tHyb = run ToddCoxeter.Hybrid
          val () = check (tag ^ ": Hlt order", #numCosets tHlt = expectedOrder)
          val () = check (tag ^ ": Felsch order", #numCosets tFel = expectedOrder)
          val () = check (tag ^ ": Hybrid order", #numCosets tHyb = expectedOrder)
          val () = check (tag ^ ": Hlt isStandard", ToddCoxeter.isStandard tHlt)
          val () = check (tag ^ ": all 3 strategies agree on standard table",
                          tHlt = tFel andalso tFel = tHyb)
          val () = check (tag ^ ": standardize idempotent",
                          ToddCoxeter.standardize tHlt = tHlt)
          val reps = ToddCoxeter.cosetRepresentatives tHlt
          val () = check (tag ^ ": reps length", Vector.length reps = expectedOrder)
          val () = check (tag ^ ": rep[0] = 1", FreeGroup.isIdentity (Vector.sub (reps, 0)))
          val () = check (tag ^ ": traceWord(0, rep[c]) = SOME c for all c",
                          List.all (fn i =>
                            ToddCoxeter.traceWord (tHlt, 0, Vector.sub (reps, i)) = SOME i)
                            (List.tabulate (expectedOrder, fn i => i)))
          val {permGroup, genImages} = ToddCoxeter.cosetAction tHlt
          val () = check (tag ^ ": cosetAction PermGroup order",
                          PermGroup.order permGroup = inf expectedOrder)
          val pCtx = Perm.groupCtx expectedOrder
          val () = check (tag ^ ": all relators map to identity perm",
                          List.all (fn r =>
                            Perm.isIdentity (FreeGroup.evalIn pCtx (r, genImages)))
                            (FpGroup.relators g))
        in
          ()
        end

      val () = checkAllStrategies ("TC A4 (2,3,3)", a4, 12)
      val () = checkAllStrategies ("TC S4 (2,3,4)", s4, 24)
      val () = checkAllStrategies ("TC A5 (2,3,5)", a5, 60)
      val () = checkAllStrategies ("TC PSL(2,7)", psl27, 168)

      (* Length-1 relator group <a, b | a, b^5> -> C5 *)
      val gLen1 = FpGroup.make (fg2, [a, powW (b, 5)])
      val () = checkAllStrategies ("TC length-1 relator C5", gLen1, 5)

      (* Index of subgroup: <b, a*b*a^-1> <= S4 has index 2 *)
      val () = check ("TC index [S4 : A4] = 2",
                      ToddCoxeter.index bdg (s4, [b, FreeGroup.conjugate (b, a)]) = MathError.Decided 2)

      (* 16 MiB Bomb: infinite Coxeter (2,3,7) under ALL 3 strategies *)
      val cox237 = vonDyck (2, 3, 7)
      val bombBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 1500,
        maxBacktrackNodes = 4096,
        maxRewriteRules = 256,
        maxFsaStates = 1024,
        maxSubgroups = 128,
        maxCompTreeDepth = 16
      }
      val () =
        List.app (fn (nm, st) =>
          case ToddCoxeter.enumerate bombBdg {strategy = st, standardize = false} (cox237, []) of
            MathError.Undetermined {partial, ...} =>
              check ("TC bomb (2,3,7) " ^ nm ^ " Undetermined <= 1500",
                     #activeCosets partial <= 1500 andalso #maxCosetsReached partial <= 1500)
          | MathError.Decided _ =>
              check ("TC bomb (2,3,7) " ^ nm ^ " must not decide", false))
          [("Hlt", ToddCoxeter.Hlt), ("Felsch", ToddCoxeter.Felsch), ("Hybrid", ToddCoxeter.Hybrid)]

      (* Sims Low-Index Subgroups verified against GAP 4.12.1 *)
      fun verifyLowIndex (tag : string, g : FpGroup.t, opts : ToddCoxeter.low_index_opts,
                          expectedIndices : int list) : ToddCoxeter.low_index_entry list =
        case ToddCoxeter.lowIndexSubgroups bdg opts g of
          MathError.Undetermined {reason, ...} =>
            raise Fail (tag ^ " unexpectedly Undetermined: " ^ reason)
        | MathError.Decided entries =>
            let
              val gotIndices = List.map #index entries
              val () = check (tag ^ ": exact indices match GAP", gotIndices = expectedIndices)
              val () =
                List.app (fn e =>
                  (check (tag ^ ": entry table isStandard", ToddCoxeter.isStandard (#cosetTable e));
                   check (tag ^ ": entry subgroupGens fix coset 0",
                          List.all (fn w => ToddCoxeter.traceWord (#cosetTable e, 0, w) = SOME 0)
                            (#subgroupGens e));
                   check (tag ^ ": TC index matches entry index",
                          ToddCoxeter.index bdg (g, #subgroupGens e) = MathError.Decided (#index e))))
                  entries
            in
              entries
            end

      (* F2 up to index 3: 1 index-1, 3 index-2, 7 index-3 (total 11); normal: 1, 3, 4 (total 8) *)
      val f2 = FpGroup.make (fg2, [])
      val _ = verifyLowIndex ("LIS F2 <= 3", f2,
                {minIndex = 1, maxIndex = 3, normalOnly = false},
                [1, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3])
      val _ = verifyLowIndex ("LIS F2 normal <= 3", f2,
                {minIndex = 1, maxIndex = 3, normalOnly = true},
                [1, 2, 2, 2, 3, 3, 3, 3])

      (* A5 up to index 6 -> [1, 5, 6] (3 classes); up to index 10 -> [1, 5, 6, 10] (4 classes); normal -> [1] *)
      val _ = verifyLowIndex ("LIS A5 <= 6", a5,
                {minIndex = 1, maxIndex = 6, normalOnly = false},
                [1, 5, 6])
      val _ = verifyLowIndex ("LIS A5 <= 10", a5,
                {minIndex = 1, maxIndex = 10, normalOnly = false},
                [1, 5, 6, 10])
      val _ = verifyLowIndex ("LIS A5 normal <= 10", a5,
                {minIndex = 1, maxIndex = 10, normalOnly = true},
                [1])

      (* S4 up to index 4 -> [1, 2, 3, 4], normal -> [1, 2]; up to index 6 -> [1, 2, 3, 4, 6, 6, 6], normal -> [1, 2, 6] *)
      val _ = verifyLowIndex ("LIS S4 <= 4", s4,
                {minIndex = 1, maxIndex = 4, normalOnly = false},
                [1, 2, 3, 4])
      val _ = verifyLowIndex ("LIS S4 normal <= 4", s4,
                {minIndex = 1, maxIndex = 4, normalOnly = true},
                [1, 2])
      val _ = verifyLowIndex ("LIS S4 <= 6", s4,
                {minIndex = 1, maxIndex = 6, normalOnly = false},
                [1, 2, 3, 4, 6, 6, 6])
      val _ = verifyLowIndex ("LIS S4 normal <= 6", s4,
                {minIndex = 1, maxIndex = 6, normalOnly = true},
                [1, 2, 6])

      (* Domain & budget errors *)
      (* Incomplete table, out-of-range traceWord, and non-standard table standardization *)
      val incompleteTbl : ToddCoxeter.coset_table = {
        numCosets = 2,
        numGens = 1,
        image = Vector.fromList [vec [1], vec [~1]],
        invImage = Vector.fromList [vec [~1], vec [0]]
      }
      val () = checkRaisesKind ("TC cosetAction incomplete table", MathError.Domain, fn () =>
        ToddCoxeter.cosetAction incompleteTbl)
      val () = checkRaisesKind ("TC cosetRepresentatives incomplete table", MathError.Domain, fn () =>
        ToddCoxeter.cosetRepresentatives incompleteTbl)
      val () = check ("TC traceWord on undefined slot = NONE",
                      ToddCoxeter.traceWord (incompleteTbl, 1, a) = NONE)
      val () = check ("TC traceWord out-of-range coset = NONE",
                      ToddCoxeter.traceWord (incompleteTbl, 5, a) = NONE)
      val () = check ("TC traceWord out-of-range letter = NONE",
                      ToddCoxeter.traceWord (incompleteTbl, 0, b) = NONE)
      val nonStdTbl : ToddCoxeter.coset_table = {
        numCosets = 3,
        numGens = 1,
        image = Vector.fromList [vec [2], vec [0], vec [1]],
        invImage = Vector.fromList [vec [1], vec [2], vec [0]]
      }
      val () = check ("TC nonStdTbl isStandard = false", not (ToddCoxeter.isStandard nonStdTbl))
      val stdFixed = ToddCoxeter.standardize nonStdTbl
      val () = check ("TC standardize restores isStandard = true", ToddCoxeter.isStandard stdFixed)
      val () = check ("TC standardize preserves C3 order",
                      PermGroup.order (#permGroup (ToddCoxeter.cosetAction stdFixed)) = inf 3)

      (* LIS minIndex > 1, 0-gen group, and length-1 relator group C6 *)
      val _ = verifyLowIndex ("LIS A5 5..6", a5,
                {minIndex = 5, maxIndex = 6, normalOnly = false},
                [5, 6])
      val triv0 = FpGroup.fromRelators (0, [])
      val _ = verifyLowIndex ("LIS 0-gen group", triv0,
                {minIndex = 1, maxIndex = 3, normalOnly = false},
                [1])
      val gLen1C6 = FpGroup.make (fg2, [a, powW (b, 6)])
      val _ = verifyLowIndex ("LIS length-1 relator C6", gLen1C6,
                {minIndex = 1, maxIndex = 6, normalOnly = true},
                [1, 2, 3, 6])

      val () = checkRaisesKind ("LIS bad minIndex 0", MathError.Domain, fn () =>
        ToddCoxeter.lowIndexSubgroups bdg {minIndex = 0, maxIndex = 2, normalOnly = false} s4)
      val () = checkRaisesKind ("LIS maxIndex < minIndex", MathError.Domain, fn () =>
        ToddCoxeter.lowIndexSubgroups bdg {minIndex = 3, maxIndex = 2, normalOnly = false} s4)
      val tinyNodesBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 100,
        maxBacktrackNodes = 5,
        maxRewriteRules = 64,
        maxFsaStates = 64,
        maxSubgroups = 64,
        maxCompTreeDepth = 8
      }
      val () =
        case ToddCoxeter.lowIndexSubgroups tinyNodesBdg {minIndex = 1, maxIndex = 5, normalOnly = false} f2 of
          MathError.Undetermined _ => check ("LIS tiny backtrack budget Undetermined", true)
        | MathError.Decided _ => check ("LIS tiny backtrack budget Undetermined", false)
    in
      ()
    end

  (* =====================================================================
     3. RwsGroup (H83) tests
     ===================================================================== *)

  fun testRwsGroup (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x

      val fg2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (fg2, 1)
      val b = FreeGroup.generator (fg2, 2)

      (* Free group F2: immediately confluent, infinite, exact sphere sizes 1, 4, 12, 36 *)
      val f2 = FpGroup.make (fg2, [])
      val rwsF2 = RwsGroup.fromFpGroup (f2, RwsGroup.ShortLex)
      val () = check ("RWS F2 isConfluent", RwsGroup.isConfluent rwsF2)
      val () = check ("RWS F2 verifyConfluent", RwsGroup.verifyConfluent bdg rwsF2)
      val () = check ("RWS F2 orderOpt = NONE", RwsGroup.orderOpt bdg rwsF2 = MathError.Decided NONE)
      val () = check ("RWS F2 enumerateWords <= 3 count = 53",
                      List.length (RwsGroup.enumerateWords bdg (rwsF2, 3)) = 53)

      (* Helper to complete and verify a finite group RWS *)
      fun completeAndCheck (tag : string, g : FpGroup.t, ord : RwsGroup.ordering, expectedOrder : int) : RwsGroup.t =
        let
          val raw = RwsGroup.fromFpGroup (g, ord)
        in
          case RwsGroup.knuthBendix bdg raw of
            MathError.Undetermined {reason, ...} =>
              raise Fail (tag ^ " KB unexpectedly Undetermined: " ^ reason)
          | MathError.Decided conf =>
              let
                val () = check (tag ^ ": isConfluent", RwsGroup.isConfluent conf)
                val () = check (tag ^ ": verifyConfluent", RwsGroup.verifyConfluent bdg conf)
                val () = check (tag ^ ": orderOpt = " ^ Int.toString expectedOrder,
                                RwsGroup.orderOpt bdg conf = MathError.Decided (SOME (inf expectedOrder)))
                val () = check (tag ^ ": all defining relators reduce to 1",
                                List.all (fn r => Vector.length (RwsGroup.reduce (conf, FreeGroup.toRaw r)) = 0)
                                  (FpGroup.relators g))
              in
                conf
              end
        end

      (* S3, D5, S4 under ShortLex *)
      val s3 = vonDyck (2, 3, 2)
      val rwsS3 = completeAndCheck ("RWS S3 ShortLex", s3, RwsGroup.ShortLex, 6)
      val s3Elts = RwsGroup.enumerateWords bdg (rwsS3, 10)
      val () = check ("RWS S3 enumerateWords count = 6", List.length s3Elts = 6)
      val () = check ("RWS S3 groupCtx axioms hold on all 6 elements",
                      GroupOps.verifyGroupAxioms (RwsGroup.groupCtx rwsS3, s3Elts))

      val d5 = FpGroup.make (fg2, [powW (a, 5), powW (b, 2), powW (FreeGroup.mul (a, b), 2)])
      val _ = completeAndCheck ("RWS D5 ShortLex", d5, RwsGroup.ShortLex, 10)

      val s4 = vonDyck (2, 3, 4)
      val rwsS4 = completeAndCheck ("RWS S4 ShortLex", s4, RwsGroup.ShortLex, 24)
      val () = check ("RWS S4 mul/inv law",
                      RwsGroup.equalWord (rwsS4,
                        RwsGroup.mul (rwsS4, vec [1, 2, 1], RwsGroup.inv (rwsS4, vec [1, 2, 1])),
                        vec []))

      (* Non-confluent RWS orderOpt must return Undetermined & verifyConfluent returns false *)
      val rawS3 = RwsGroup.fromFpGroup (s3, RwsGroup.ShortLex)
      val () = check ("RWS uncompleted S3 verifyConfluent = false", not (RwsGroup.verifyConfluent bdg rawS3))
      val () =
        case RwsGroup.orderOpt bdg rawS3 of
          MathError.Undetermined _ => check ("RWS uncompleted orderOpt = Undetermined", true)
        | MathError.Decided _ => check ("RWS uncompleted orderOpt = Undetermined", false)

      (* 0-gen trivial group RWS and fromRules / accessors *)
      val rwsTriv0 = RwsGroup.fromFpGroup (FpGroup.fromRelators (0, []), RwsGroup.ShortLex)
      val () = check ("RWS 0-gen numGenerators = 0", RwsGroup.numGenerators rwsTriv0 = 0)
      val () = check ("RWS 0-gen isConfluent", RwsGroup.isConfluent rwsTriv0)
      val () = check ("RWS 0-gen orderOpt = SOME 1",
                      RwsGroup.orderOpt bdg rwsTriv0 = MathError.Decided (SOME (inf 1)))
      val () = check ("RWS 0-gen enumerateWords = [[]]",
                      RwsGroup.enumerateWords bdg (rwsTriv0, 3) = [vec []])
      val rwsReoriented = RwsGroup.fromRules (1, RwsGroup.ShortLex, [{lhs = vec [], rhs = vec [1, 1]}])
      val () = check ("RWS fromRules orderingKind = ShortLex",
                      RwsGroup.orderingKind rwsReoriented = RwsGroup.ShortLex)
      val () = check ("RWS fromRules non-empty rules",
                      RwsGroup.numRules rwsReoriented = List.length (RwsGroup.rules rwsReoriented)
                      andalso RwsGroup.numRules rwsReoriented >= 3)

      (* Heisenberg(3) nilpotent group of order 27 under 3-level WreathProd *)
      val fg3h = FreeGroup.makeNamed ["z", "y", "x"]
      val hz = FreeGroup.generator (fg3h, 1)
      val hy = FreeGroup.generator (fg3h, 2)
      val hx = FreeGroup.generator (fg3h, 3)
      val heis3 = FpGroup.make (fg3h, [
        powW (hz, 3), powW (hy, 3), powW (hx, 3),
        FreeGroup.commutator (hx, hz),
        FreeGroup.commutator (hy, hz),
        FreeGroup.mul (FreeGroup.commutator (hx, hy), FreeGroup.inv hz)
      ])
      val _ = completeAndCheck ("RWS Heis(3) WreathProd", heis3, RwsGroup.WreathProd (vec [0, 1, 2]), 27)

      (* 2*numGens weight vector for WtLex *)
      val _ = completeAndCheck ("RWS S3 WtLex 2n weights", s3, RwsGroup.WtLex (vec [1, 1, 2, 2]), 6)

      (* Z^2 confluent infinite ShortLex RWS *)
      val z2 = FpGroup.make (fg2, [FreeGroup.commutator (a, b)])
      val rwsZ2 =
        case RwsGroup.knuthBendix bdg (RwsGroup.fromFpGroup (z2, RwsGroup.ShortLex)) of
          MathError.Decided r => r
        | MathError.Undetermined {reason, ...} => raise Fail ("Z^2 KB failed: " ^ reason)
      val () = check ("RWS Z^2 verifyConfluent", RwsGroup.verifyConfluent bdg rwsZ2)
      val () = check ("RWS Z^2 orderOpt = NONE", RwsGroup.orderOpt bdg rwsZ2 = MathError.Decided NONE)
      val () = check ("RWS Z^2 equalWord a*b = b*a",
                      RwsGroup.equalWord (rwsZ2, vec [1, 2], vec [2, 1]))
      val () = check ("RWS Z^2 equalWord a^2*b^-1*a^-2*b = 1",
                      RwsGroup.equalWord (rwsZ2, vec [1, 1, ~2, ~1, ~1, 2], vec []))
      val () = check ("RWS Z^2 not equal a*b <> a",
                      not (RwsGroup.equalWord (rwsZ2, vec [1, 2], vec [1])))

      (* Alternative orderings: WtLex, WreathProd, Recursive *)
      val d4 = FpGroup.make (fg2, [powW (a, 4), powW (b, 2), powW (FreeGroup.mul (a, b), 2)])
      val _ = completeAndCheck ("RWS D4 WtLex", d4, RwsGroup.WtLex (vec [1, 2]), 8)
      val _ = completeAndCheck ("RWS D4 WreathProd", d4, RwsGroup.WreathProd (vec [0, 1]), 8)
      val _ = completeAndCheck ("RWS S3 Recursive", s3, RwsGroup.Recursive, 6)

      (* 16 MiB Bomb: Baumslag-Solitar BS(1, 2) = <a, b | b*a*b^-1 = a^2> under ShortLex hits rule cap *)
      val bs12 = FpGroup.make (fg2, [
        FreeGroup.mul (FreeGroup.conjugate (a, FreeGroup.inv b), powW (a, ~2))
      ])
      val tightRuleBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 512,
        maxBacktrackNodes = 512,
        maxRewriteRules = 60,
        maxFsaStates = 512,
        maxSubgroups = 64,
        maxCompTreeDepth = 16
      }
      val () =
        case RwsGroup.knuthBendix tightRuleBdg (RwsGroup.fromFpGroup (bs12, RwsGroup.ShortLex)) of
          MathError.Undetermined {partial, ...} =>
            check ("RWS bomb BS(1,2) Undetermined with <= 60 rules",
                   RwsGroup.numRules (#system partial) <= 60)
        | MathError.Decided _ =>
            (* If it miraculously converged, verify confluence *)
            check ("RWS BS(1,2) unexpected convergence", false)

      (* Domain / Budget exceptions *)
      val () = checkRaisesKind ("RWS bad generator index", MathError.Domain, fn () =>
        RwsGroup.fromRules (2, RwsGroup.ShortLex, [{lhs = vec [3], rhs = vec []}]))
      val () = checkRaisesKind ("RWS bad WtLex length", MathError.Domain, fn () =>
        RwsGroup.fromRules (2, RwsGroup.WtLex (vec [1, 2, 3]), []))
      val () = checkRaisesKind ("RWS neg maxLen", MathError.Domain, fn () =>
        RwsGroup.enumerateWords bdg (rwsF2, ~1))
    in
      ()
    end

  (* =====================================================================
     4. AutoHypGroup (H84) tests
     ===================================================================== *)

  fun testAutoHypGroup (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x

      val fg2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (fg2, 1)
      val b = FreeGroup.generator (fg2, 2)

      (* 1. Free group F2: automatic structure & exact growth (1+x)/(1-3x) *)
      val f2 = FpGroup.make (fg2, [])
      val agF2 =
        case AutoHypGroup.automaticStructure bdg f2 of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp F2 failed: " ^ reason)
      val () = check ("AutoHyp F2 orderOpt = NONE", AutoHypGroup.orderOpt agF2 = NONE)
      val () = check ("AutoHyp F2 dfaNumStates >= 2",
                      AutoHypGroup.dfaNumStates (AutoHypGroup.wordAcceptor agF2) >= 2)
      val gsF2 = AutoHypGroup.growthSeries agF2
      val () = check ("AutoHyp F2 growth num = [1, 1]", #num gsF2 = infVec [1, 1])
      val () = check ("AutoHyp F2 growth den = [1, -3]", #den gsF2 = infVec [1, ~3])
      val () = check ("AutoHyp F2 growthCoeffs 0..5",
                      AutoHypGroup.growthCoeffs (agF2, 5) = infVec [1, 4, 12, 36, 108, 324])
      val rfF2 = AutoHypGroup.growthRatFunc agF2
      val () = check ("AutoHyp F2 growthRatFunc(1/5) = 3",
                      RatFunc.eval RingCtx.ratFieldCtx (rfF2, Rational.make (inf 1, inf 5))
                      = Rational.fromInt 3)
      val () = check ("AutoHyp F2 dfaAccepts reduced word",
                      AutoHypGroup.dfaAccepts (AutoHypGroup.wordAcceptor agF2, vec [1, 2, ~1]))
      val () = check ("AutoHyp F2 dfaAccepts rejects unreduced word",
                      not (AutoHypGroup.dfaAccepts (AutoHypGroup.wordAcceptor agF2, vec [1, ~1])))
      val () = check ("AutoHyp F2 enumerateWords <= 2 count = 17",
                      List.length (AutoHypGroup.enumerateWords bdg (agF2, 2)) = 17)

      (* 2. Z^2: automatic structure & exact growth (1+x)^2 / (1-x)^2 *)
      val z2 = FpGroup.make (fg2, [FreeGroup.commutator (a, b)])
      val agZ2 =
        case AutoHypGroup.automaticStructure bdg z2 of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp Z^2 failed: " ^ reason)
      val () = check ("AutoHyp Z^2 orderOpt = NONE", AutoHypGroup.orderOpt agZ2 = NONE)
      val gsZ2 = AutoHypGroup.growthSeries agZ2
      val () = check ("AutoHyp Z^2 growth num = [1, 2, 1]", #num gsZ2 = infVec [1, 2, 1])
      val () = check ("AutoHyp Z^2 growth den = [1, -2, 1]", #den gsZ2 = infVec [1, ~2, 1])
      val () = check ("AutoHyp Z^2 growthCoeffs 0..5 = [1,4,8,12,16,20]",
                      AutoHypGroup.growthCoeffs (agZ2, 5) = infVec [1, 4, 8, 12, 16, 20])
      val () = check ("AutoHyp Z^2 equalWord b*a = a*b",
                      AutoHypGroup.equalWord (agZ2, vec [2, 1], vec [1, 2]))
      val () = check ("AutoHyp Z^2 reduce [b, a] = [a, b]",
                      AutoHypGroup.reduce (agZ2, vec [2, 1]) = vec [1, 2])
      val () = check ("AutoHyp Z^2 equalWord [a,b] = 1",
                      AutoHypGroup.equalWord (agZ2, vec [~1, ~2, 1, 2], vec []))

      (* 3. Finite groups S3, D5, S4: automaticStructure & fromRwsGroup *)
      val s3 = vonDyck (2, 3, 2)
      val agS3 =
        case AutoHypGroup.automaticStructure bdg s3 of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp S3 failed: " ^ reason)
      val () = check ("AutoHyp S3 orderOpt = SOME 6", AutoHypGroup.orderOpt agS3 = SOME (inf 6))
      val gsS3 = AutoHypGroup.growthSeries agS3
      val () = check ("AutoHyp S3 growth den = [1]", #den gsS3 = infVec [1])
      val () = check ("AutoHyp S3 sum(num) = 6",
                      Vector.foldl IntInf.+ (inf 0) (#num gsS3) = inf 6)

      val s4 = vonDyck (2, 3, 4)
      val agS4 =
        case AutoHypGroup.automaticStructure bdg s4 of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp S4 failed: " ^ reason)
      val () = check ("AutoHyp S4 orderOpt = SOME 24", AutoHypGroup.orderOpt agS4 = SOME (inf 24))
      val gsS4 = AutoHypGroup.growthSeries agS4
      val () = check ("AutoHyp S4 sum(num) = 24",
                      Vector.foldl IntInf.+ (inf 0) (#num gsS4) = inf 24)
      val () = check ("AutoHyp S4 equalWord (ab)^4 = 1",
                      AutoHypGroup.equalWord (agS4, vec [1, 2, 1, 2, 1, 2, 1, 2], vec []))

      (* fromRwsGroup directly *)
      val rwsS3 =
        case RwsGroup.knuthBendix bdg (RwsGroup.fromFpGroup (s3, RwsGroup.ShortLex)) of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "S3 KB failed"
      val agS3FromRws =
        case AutoHypGroup.fromRwsGroup bdg rwsS3 of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("fromRwsGroup S3 failed: " ^ reason)
      val () = check ("AutoHyp fromRwsGroup S3 order = 6",
                      AutoHypGroup.orderOpt agS3FromRws = SOME (inf 6))

      (* 3b. Infinite automatic groups: PSL(2, Z) = C2 * C3, D_inf = C2 * C2, Klein bottle, 0-gen *)
      val psl2z = FpGroup.make (fg2, [powW (a, 2), powW (b, 3)])
      val agPsl2z =
        case AutoHypGroup.automaticStructure bdg psl2z of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp PSL(2,Z) failed: " ^ reason)
      val gsPsl2z = AutoHypGroup.growthSeries agPsl2z
      val () = check ("AutoHyp PSL(2,Z) growth num = [1, 3, 2]", #num gsPsl2z = infVec [1, 3, 2])
      val () = check ("AutoHyp PSL(2,Z) growth den = [1, 0, -2]", #den gsPsl2z = infVec [1, 0, ~2])
      val () = check ("AutoHyp PSL(2,Z) growthCoeffs 0..6",
                      AutoHypGroup.growthCoeffs (agPsl2z, 6) = infVec [1, 3, 4, 6, 8, 12, 16])

      val dinf = FpGroup.make (fg2, [powW (a, 2), powW (b, 2)])
      val agDinf =
        case AutoHypGroup.automaticStructure bdg dinf of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp D_inf failed: " ^ reason)
      val gsDinf = AutoHypGroup.growthSeries agDinf
      val () = check ("AutoHyp D_inf growth num = [1, 1]", #num gsDinf = infVec [1, 1])
      val () = check ("AutoHyp D_inf growth den = [1, -1]", #den gsDinf = infVec [1, ~1])

      val klein = FpGroup.make (fg2, [FreeGroup.mul (FreeGroup.conjugate (b, FreeGroup.inv a), b)])
      val agKlein =
        case AutoHypGroup.automaticStructure bdg klein of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp Klein failed: " ^ reason)
      val gsKlein = AutoHypGroup.growthSeries agKlein
      val () = check ("AutoHyp Klein growth = (1+x)^2/(1-x)^2",
                      #num gsKlein = infVec [1, 2, 1] andalso #den gsKlein = infVec [1, ~2, 1])

      val agTriv0 =
        case AutoHypGroup.automaticStructure bdg (FpGroup.fromRelators (0, [])) of
          MathError.Decided ag => ag
        | MathError.Undetermined {reason, ...} => raise Fail ("AutoHyp triv0 failed: " ^ reason)
      val () = check ("AutoHyp 0-gen orderOpt = SOME 1", AutoHypGroup.orderOpt agTriv0 = SOME (inf 1))
      val () = check ("AutoHyp 0-gen growth = 1/1",
                      AutoHypGroup.growthSeries agTriv0 = {num = infVec [1], den = infVec [1]})

      (* 4. Small Cancellation C'(1/6), Dehn's Algorithm, and Gromov Hyperbolicity *)
      (* Surface group pi_1(Sigma_2) = <a, b, c, d | [a, b] * [c, d] = 1> *)
      val fg4 = FreeGroup.makeNamed ["a", "b", "c", "d"]
      val ga = FreeGroup.generator (fg4, 1)
      val gb = FreeGroup.generator (fg4, 2)
      val gc = FreeGroup.generator (fg4, 3)
      val gd = FreeGroup.generator (fg4, 4)
      val relSig2 = FreeGroup.mul (FreeGroup.commutator (ga, gb), FreeGroup.commutator (gc, gd))
      val sigma2 = FpGroup.make (fg4, [relSig2])
      val certSig2 = AutoHypGroup.testSmallCancellation sigma2
      val () = check ("SmallCancel Sigma_2 pieceBound = 1/8",
                      #pieceBound certSig2 = Rational.make (inf 1, inf 8))
      val () = check ("SmallCancel Sigma_2 isCPrimeOneSixth = true",
                      #isCPrimeOneSixth certSig2)
      val () = check ("SmallCancel Sigma_2 has 16 Dehn rules",
                      List.length (#dehnRules certSig2) = 16)
      val () = check ("AutoHyp isHyperbolic Sigma_2 = Decided true",
                      AutoHypGroup.isHyperbolic bdg sigma2 = MathError.Decided true)

      (* Dehn word problem on Sigma_2 *)
      val rawRel2 = FreeGroup.toRaw relSig2
      val () = check ("Dehn Sigma_2 reduces relator to 1",
                      Vector.length (AutoHypGroup.dehnReduce (certSig2, rawRel2)) = 0)
      val conjRel2 =
        FreeGroup.toRaw (FreeGroup.conjugate (relSig2, FreeGroup.mul (ga, FreeGroup.inv gc)))
      val () = check ("Dehn Sigma_2 reduces conjugate of relator to 1",
                      Vector.length (AutoHypGroup.dehnReduce (certSig2, conjRel2)) = 0)
      val prodConj2 =
        FreeGroup.toRaw
          (FreeGroup.mul
            (FreeGroup.conjugate (relSig2, gb),
             FreeGroup.conjugate (FreeGroup.inv relSig2, gd)))
      val () = check ("Dehn Sigma_2 reduces product of two conjugates to 1",
                      Vector.length (AutoHypGroup.dehnReduce (certSig2, prodConj2)) = 0)
      val () = check ("Dehn Sigma_2 keeps non-trivial word a*b*c*d non-empty",
                      Vector.length (AutoHypGroup.dehnReduce (certSig2, vec [1, 2, 3, 4])) > 0)

      (* Surface group pi_1(Sigma_3) -> pieceBound = 1/12 *)
      val fg6 = FreeGroup.make 6
      val relSig3 =
        FreeGroup.mul
          (FreeGroup.mul
            (FreeGroup.commutator (FreeGroup.generator (fg6, 1), FreeGroup.generator (fg6, 2)),
             FreeGroup.commutator (FreeGroup.generator (fg6, 3), FreeGroup.generator (fg6, 4))),
           FreeGroup.commutator (FreeGroup.generator (fg6, 5), FreeGroup.generator (fg6, 6)))
      val sigma3 = FpGroup.make (fg6, [relSig3])
      val certSig3 = AutoHypGroup.testSmallCancellation sigma3
      val () = check ("SmallCancel Sigma_3 pieceBound = 1/12",
                      #pieceBound certSig3 = Rational.make (inf 1, inf 12))
      val () = check ("SmallCancel Sigma_3 isCPrimeOneSixth = true", #isCPrimeOneSixth certSig3)

      (* Non-hyperbolic Z^2 and F2 x Z certified false via Z^2 obstruction *)
      val certZ2 = AutoHypGroup.testSmallCancellation z2
      val () = check ("SmallCancel Z^2 pieceBound = 1/4",
                      #pieceBound certZ2 = Rational.make (inf 1, inf 4))
      val () = check ("SmallCancel Z^2 isCPrimeOneSixth = false",
                      not (#isCPrimeOneSixth certZ2))
      val () = check ("AutoHyp isHyperbolic Z^2 = Decided false",
                      AutoHypGroup.isHyperbolic bdg z2 = MathError.Decided false)
      val f2xZ = FpGroup.directProduct (f2, FpGroup.fromRelators (1, []))
      val () = check ("AutoHyp isHyperbolic F2 x Z = Decided false",
                      AutoHypGroup.isHyperbolic bdg f2xZ = MathError.Decided false)
      val () = check ("AutoHyp isHyperbolic F2 = Decided true",
                      AutoHypGroup.isHyperbolic bdg f2 = MathError.Decided true)
      val () = check ("AutoHyp isHyperbolic S4 (finite) = Decided true",
                      AutoHypGroup.isHyperbolic bdg s4 = MathError.Decided true)

      (* 16 MiB Bomb: tiny FSA/rule cap on (2,3,7) -> clean Undetermined *)
      val cox237 = vonDyck (2, 3, 7)
      val tinyAutoBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 256,
        maxBacktrackNodes = 256,
        maxRewriteRules = 20,
        maxFsaStates = 20,
        maxSubgroups = 32,
        maxCompTreeDepth = 8
      }
      val () =
        case AutoHypGroup.automaticStructure tinyAutoBdg cox237 of
          MathError.Undetermined _ => check ("AutoHyp bomb (2,3,7) clean Undetermined", true)
        | MathError.Decided _ => check ("AutoHyp bomb (2,3,7) clean Undetermined", false)

      (* Domain errors *)
      val () = checkRaisesKind ("AutoHyp growthCoeffs neg maxLen", MathError.Domain, fn () =>
        AutoHypGroup.growthCoeffs (agF2, ~1))
      val () = checkRaisesKind ("AutoHyp enumerateWords neg maxLen", MathError.Domain, fn () =>
        AutoHypGroup.enumerateWords bdg (agF2, ~1))
    in
      ()
    end

  (* =====================================================================
     5. FpSemigroup (H86) tests
     ===================================================================== *)

  fun testFpSemigroup (c : counters) : unit =
    let
      val check = check c
      fun checkRaisesKind x = checkRaisesWith c x

      (* 1. Full transformation monoid T_3 (GAP-verified: order 27, 10 idempotents,
            3 D-classes sizes [3, 6, 18], 7 L-classes, 5 R-classes, 13 H-classes,
            Schutzenberger groups C1, S2, S3) *)
      val t3Gens = [
        vec [1, 0, 2],  (* transposition (0 1) *)
        vec [1, 2, 0],  (* 3-cycle (0 1 2) *)
        vec [0, 1, 1]   (* rank-2 collapse *)
      ]
      val t3 =
        case FpSemigroup.fromTransformations bdg (3, t3Gens) of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("T_3 failed: " ^ reason)
      val () = check ("Sgp T_3 degree = 3", FpSemigroup.transDegree t3 = 3)
      val () = check ("Sgp T_3 order = 27", FpSemigroup.transOrder t3 = 27)
      val () = check ("Sgp T_3 elements length = 27", List.length (FpSemigroup.transElements t3) = 27)
      val () = check ("Sgp T_3 idempotents = 10", List.length (FpSemigroup.idempotents t3) = 10)
      val () = check ("Sgp T_3 isRegular = true", FpSemigroup.isRegular t3)
      val () = check ("Sgp T_3 isInverse = false", not (FpSemigroup.isInverse t3))
      val () = check ("Sgp T_3 isGroup = false", not (FpSemigroup.isGroup t3))
      val () = check ("Sgp T_3 transMember [0,0,0]", FpSemigroup.transMember (t3, vec [0, 0, 0]))

      (* Right-action check: (0)(a*b) = ((0)a)b *)
      val () = check ("Sgp right-action transMul",
                      FpSemigroup.transMul (vec [1, 0, 2], vec [1, 2, 0]) = vec [2, 1, 0])

      val gsT3 = FpSemigroup.greenRelations bdg t3
      val () = check ("Sgp T_3 7 L-classes", List.length (#lClasses gsT3) = 7)
      val () = check ("Sgp T_3 5 R-classes", List.length (#rClasses gsT3) = 5)
      val () = check ("Sgp T_3 13 H-classes", List.length (#hClasses gsT3) = 13)
      val () = check ("Sgp T_3 3 D-classes", List.length (#dClasses gsT3) = 3)
      val () = check ("Sgp T_3 3 J-classes", List.length (#jClasses gsT3) = 3)

      val dSizesT3 =
        ListSort.sort Int.compare
          (List.map (fn d => List.length (#lClasses d) * List.length (#rClasses d) * (#hClassSize d))
            (#dClasses gsT3))
      val () = check ("Sgp T_3 D-class sizes = [3, 6, 18]", dSizesT3 = [3, 6, 18])

      val schutzOrdersT3 =
        ListSort.sort IntInf.compare
          (List.map (fn d => PermGroup.order (#schutzenberger d)) (#dClasses gsT3))
      val () = check ("Sgp T_3 Schutzenberger orders = [1, 2, 6]",
                      schutzOrdersT3 = [inf 1, inf 2, inf 6])

      (* Check rank-2 D-class eggbox: 3x3 with 6 true (idempotent H-classes) and 3 false *)
      val rank2D =
        case List.find (fn d => #hClassSize d = 2) (#dClasses gsT3) of
          SOME d => d
        | NONE => raise Fail "T_3 rank-2 D-class missing"
      val egg2 = FpSemigroup.eggboxMatrix rank2D
      val egg2Trues =
        Vector.foldl (fn (row, acc) =>
          Vector.foldl (fn (b, a) => if b then a + 1 else a) acc row) 0 egg2
      val () = check ("Sgp T_3 rank-2 eggbox 3x3 with 6 idempotent H-classes",
                      Vector.length egg2 = 3 andalso Vector.length (Vector.sub (egg2, 0)) = 3
                      andalso egg2Trues = 6)

      (* Non-group H-class in rank-2 D-class still has Schutzenberger group of order 2!
         Map [1, 2, 2] has kernel {{0},{1,2}} and image {1,2}, so NOT an idempotent ([1,2,2]^2 = [2,2,2])! *)
      val nonGroupH = FpSemigroup.hClass (t3, vec [1, 2, 2])
      val () = check ("Sgp T_3 [1,2,2] H-class non-group (isRegular=false) size 2",
                      not (#isRegular nonGroupH) andalso List.length (#elements nonGroupH) = 2)
      val () = check ("Sgp T_3 [1,2,2] Schutzenberger group order = 2",
                      PermGroup.order (FpSemigroup.schutzenbergerGroup bdg (t3, vec [1, 2, 2])) = inf 2)

      (* 2. Brandt semigroup B_2 (both transformation and FP presentation) *)
      val b2Trans =
        case FpSemigroup.fromTransformations bdg (3, [vec [0, 1, 0], vec [0, 2, 0], vec [0, 0, 1]]) of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("B_2 trans failed: " ^ reason)
      val () = check ("Sgp B_2 trans order = 5", FpSemigroup.transOrder b2Trans = 5)
      val () = check ("Sgp B_2 idempotents = 3", List.length (FpSemigroup.idempotents b2Trans) = 3)
      val () = check ("Sgp B_2 isRegular = true", FpSemigroup.isRegular b2Trans)
      val () = check ("Sgp B_2 isInverse = true", FpSemigroup.isInverse b2Trans)
      val () = check ("Sgp B_2 isGroup = false", not (FpSemigroup.isGroup b2Trans))
      val gsB2 = FpSemigroup.greenRelations bdg b2Trans
      val () = check ("Sgp B_2 2 D-classes", List.length (#dClasses gsB2) = 2)

      val b2Fp =
        FpSemigroup.makeSemigroup (2, [
          (vec [1, 1], vec [2, 2]),
          (vec [1, 2, 1], vec [1]),
          (vec [2, 1, 2], vec [2]),
          (vec [1, 1, 1], vec [1, 1]),
          (vec [1, 1, 2], vec [1, 1]),
          (vec [2, 1, 1], vec [1, 1])
        ])
      val b2FromFp =
        case FpSemigroup.toTransformationSemigroup bdg b2Fp of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("B_2 FP TC failed: " ^ reason)
      val () = check ("Sgp B_2 FP TC order = 5", FpSemigroup.transOrder b2FromFp = 5)
      val () = check ("Sgp B_2 FP TC isInverse = true", FpSemigroup.isInverse b2FromFp)
      val () = check ("Sgp B_2 FP TC idempotents = 3", List.length (FpSemigroup.idempotents b2FromFp) = 3)

      (* 3. Finite cyclic semigroup & monoid <a | a^5 = a^2> *)
      val cycSgpFp = FpSemigroup.makeSemigroup (1, [(vec [1, 1, 1, 1, 1], vec [1, 1])])
      val () = check ("Sgp cyc isMonoid = false", not (FpSemigroup.isMonoid cycSgpFp))
      val cycSgp =
        case FpSemigroup.toTransformationSemigroup bdg cycSgpFp of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("cycSgp TC failed: " ^ reason)
      val () = check ("Sgp <a|a^5=a^2> semigroup order = 4", FpSemigroup.transOrder cycSgp = 4)
      val () = check ("Sgp <a|a^5=a^2> semigroup 1 idempotent",
                      List.length (FpSemigroup.idempotents cycSgp) = 1)
      val () = check ("Sgp <a|a^5=a^2> isRegular = false", not (FpSemigroup.isRegular cycSgp))
      val gsCyc = FpSemigroup.greenRelations bdg cycSgp
      val () = check ("Sgp <a|a^5=a^2> 2 D-classes", List.length (#dClasses gsCyc) = 2)
      val () = check ("Sgp <a|a^5=a^2> Schutzenberger orders = [1, 3]",
                      ListSort.sort IntInf.compare
                        (List.map (fn d => PermGroup.order (#schutzenberger d)) (#dClasses gsCyc))
                      = [inf 1, inf 3])

      val cycMonFp = FpSemigroup.makeMonoid (1, [(vec [1, 1, 1, 1, 1], vec [1, 1])])
      val () = check ("Sgp cycMon isMonoid = true", FpSemigroup.isMonoid cycMonFp)
      val cycMon =
        case FpSemigroup.toTransformationSemigroup bdg cycMonFp of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("cycMon TC failed: " ^ reason)
      val () = check ("Monoid <a|a^5=a^2> order = 5", FpSemigroup.transOrder cycMon = 5)
      val () = check ("Monoid <a|a^5=a^2> 2 idempotents",
                      List.length (FpSemigroup.idempotents cycMon) = 2)

      (* 4. Group S_3 as FP monoid *)
      val s3MonFp =
        FpSemigroup.makeMonoid (2, [
          (vec [1, 1], vec []),
          (vec [2, 2, 2], vec []),
          (vec [1, 2, 1, 2], vec [])
        ])
      val s3Mon =
        case FpSemigroup.toTransformationSemigroup bdg s3MonFp of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("S3 monoid TC failed: " ^ reason)
      val () = check ("Monoid S_3 order = 6", FpSemigroup.transOrder s3Mon = 6)
      val () = check ("Monoid S_3 isGroup = true", FpSemigroup.isGroup s3Mon)
      val () = check ("Monoid S_3 isInverse = true", FpSemigroup.isInverse s3Mon)
      val gsS3Mon = FpSemigroup.greenRelations bdg s3Mon
      val () = check ("Monoid S_3 1 D-class with Schutzenberger order 6",
                      List.length (#dClasses gsS3Mon) = 1
                      andalso PermGroup.order (#schutzenberger (List.hd (#dClasses gsS3Mon))) = inf 6)

      (* 5. Non-regular semigroup with non-trivial Schutzenberger group in a non-regular D-class (GAP-verified!) *)
      val sNonReg =
        case FpSemigroup.fromTransformations bdg (5, [vec [1, 0, 3, 2, 4], vec [2, 3, 4, 4, 4]]) of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("S_nonreg failed: " ^ reason)
      val () = check ("Sgp S_nonreg order = 5", FpSemigroup.transOrder sNonReg = 5)
      val () = check ("Sgp S_nonreg isRegular = false", not (FpSemigroup.isRegular sNonReg))
      val dNonReg = FpSemigroup.dClass bdg (sNonReg, vec [2, 3, 4, 4, 4])
      val () = check ("Sgp S_nonreg non-regular D-class has isRegular = false",
                      not (#isRegular dNonReg))
      val () = check ("Sgp S_nonreg non-regular D-class H-size = 2 and Schutzenberger = C2",
                      #hClassSize dNonReg = 2
                      andalso PermGroup.order (#schutzenberger dNonReg) = inf 2)
      val () = check ("Sgp S_nonreg non-regular D-class eggbox = [[false]]",
                      FpSemigroup.eggboxMatrix dNonReg = Vector.fromList [Vector.fromList [false]])

      (* 5b. Trivial 0-gen monoid, empty transformation semigroup, and 2-element left-zero semigroup *)
      val trivMon0 = FpSemigroup.makeMonoid (0, [])
      val () = check ("Monoid 0-gen numGenerators = 0 & relations = []",
                      FpSemigroup.numGenerators trivMon0 = 0 andalso List.null (FpSemigroup.relations trivMon0))
      val trivMonS =
        case FpSemigroup.toTransformationSemigroup bdg trivMon0 of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("trivMon0 failed: " ^ reason)
      val () = check ("Monoid 0-gen order = 1, isGroup = true",
                      FpSemigroup.transOrder trivMonS = 1 andalso FpSemigroup.isGroup trivMonS)

      val emptySgp =
        case FpSemigroup.fromTransformations bdg (3, []) of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("emptySgp failed: " ^ reason)
      val () = check ("Sgp empty gens order = 0, isGroup = false, isRegular = true",
                      FpSemigroup.transOrder emptySgp = 0
                      andalso not (FpSemigroup.isGroup emptySgp)
                      andalso FpSemigroup.isRegular emptySgp)

      val leftZeroFp =
        FpSemigroup.makeSemigroup (2, [
          (vec [1, 1], vec [1]),
          (vec [1, 2], vec [1]),
          (vec [2, 1], vec [2]),
          (vec [2, 2], vec [2])
        ])
      val leftZero =
        case FpSemigroup.toTransformationSemigroup bdg leftZeroFp of
          MathError.Decided s => s
        | MathError.Undetermined {reason, ...} => raise Fail ("leftZero TC failed: " ^ reason)
      val () = check ("Sgp left-zero order = 2, 2 idempotents, regular, not inverse",
                      FpSemigroup.transOrder leftZero = 2
                      andalso List.length (FpSemigroup.idempotents leftZero) = 2
                      andalso FpSemigroup.isRegular leftZero
                      andalso not (FpSemigroup.isInverse leftZero))
      val lzElts = FpSemigroup.transElements leftZero
      val () = check ("Sgp left-zero lClass size 2, rClass size 1",
                      List.length (#elements (FpSemigroup.lClass (leftZero, List.hd lzElts))) = 2
                      andalso List.length (#elements (FpSemigroup.rClass (leftZero, List.hd lzElts))) = 1)

      (* 6. 16 MiB Bomb: infinite free semigroup <a | > hits maxCosets cleanly *)
      val freeSgp = FpSemigroup.makeSemigroup (1, [])
      val smallSgpBdg : GroupBudget.t = {
        math = MathBudget.strict16MiB,
        maxCosets = 300,
        maxBacktrackNodes = 256,
        maxRewriteRules = 64,
        maxFsaStates = 64,
        maxSubgroups = 32,
        maxCompTreeDepth = 8
      }
      val () =
        case FpSemigroup.toTransformationSemigroup smallSgpBdg freeSgp of
          MathError.Undetermined {partial, ...} =>
            check ("Sgp bomb free semigroup Undetermined <= 300", partial <= 300)
        | MathError.Decided _ => check ("Sgp bomb free semigroup Undetermined", false)

      (* 7. Domain & DimensionMismatch checks *)
      val () = checkRaisesKind ("Sgp 0 gens", MathError.Domain, fn () =>
        FpSemigroup.makeSemigroup (0, []))
      val () = checkRaisesKind ("Sgp empty word", MathError.Domain, fn () =>
        FpSemigroup.makeSemigroup (1, [(vec [], vec [1])]))
      val () = checkRaisesKind ("Sgp transMul mismatch", MathError.DimensionMismatch, fn () =>
        FpSemigroup.transMul (vec [0, 1], vec [0, 1, 2]))
      val () = checkRaisesKind ("Sgp bad image entry", MathError.Domain, fn () =>
        FpSemigroup.fromTransformations bdg (2, [vec [0, 2]]))
      val () = checkRaisesKind ("Sgp lClass non-member", MathError.Domain, fn () =>
        FpSemigroup.lClass (cycSgp, vec [0, 0, 0, 0, 0]))
    in
      ()
    end

  fun main () : unit =
    let
      val c = Array.array (2, 0)
    in
      testFpGroup c;
      testToddCoxeter c;
      testRwsGroup c;
      testAutoHypGroup c;
      testFpSemigroup c;
      print ("PASS FpRwsSgpTest: "
             ^ Int.toString (Array.sub (c, 1)) ^ "/" ^ Int.toString (Array.sub (c, 0))
             ^ " checks PASSED\n")
    end
end

val () = FpRwsSgpTest.main ()
