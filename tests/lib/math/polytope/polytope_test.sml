(* libraries: test/unit collections random rational simplex math/algebra math/nt math/linalg sparse/exact math/polytope *)
(* Comprehensive unit and live-oracle (Normaliz 3.10.2 & Polymake 4.11) tests
   for `lib/math/polytope`: `PolytopeBudget`, `Cone`, `Polytope`, `Polyhedron`. *)

structure PolytopeTest =
struct
  structure R = Rational
  structure C = Cone
  structure P = Polytope
  structure H = Polyhedron
  structure B = PolytopeBudget

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int) : R.t = R.fromInt n
  fun qf (a : int, b : int) : R.t = R.make (z a, z b)
  fun iv (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qv (xs : int list) : R.t vector = Vector.fromList (List.map q xs)
  fun qvf (xs : (int * int) list) : R.t vector = Vector.fromList (List.map qf xs)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun zVecShow (v : IntInf.int vector) : string =
    "(" ^ String.concatWith "," (List.tabulate (Vector.length v, fn i => IntInf.toString (Vector.sub (v, i)))) ^ ")"

  fun zVecListShow (vs : IntInf.int vector list) : string =
    "[" ^ String.concatWith ", " (List.map zVecShow vs) ^ "]"

  fun qVecShow (v : R.t vector) : string =
    "[" ^ String.concatWith ", " (List.tabulate (Vector.length v, fn i => R.toString (Vector.sub (v, i)))) ^ "]"

  fun eulerPoincareOk (d : int, fv : int list) : bool =
    let
      fun altSum ([], _, acc) = acc
        | altSum (x :: xs, sign, acc) = altSum (xs, ~sign, acc + sign * x)
      val expected = if d mod 2 = 0 then 0 else 2
    in
      altSum (fv, 1, 0) = expected
    end

  (* ---- 1. Cone DD, duality, lineality, faces, smoothness, Gorenstein ---- *)
  fun testConeCore () =
    let
      val orth3 = C.positiveOrthant 3
      val cQuad = C.fromRays (2, [qv [1, 0], qv [0, 1], qv [1, 1], qv [2, 3]])
      val cDual = C.dual cQuad
      (* Non-pointed half-space in Q^2: x_2 >= 0, with hidden lineality (1,0) and (-1,0) *)
      val halfPlane = C.fromRays (2, [qv [1, 0], qv [~1, 0], qv [0, 1]])
      val halfPlaneH = C.fromInequalities (2, [qv [0, 1]])
      (* Non-full-dimensional cone in Q^3: span in x+y+z=0? Simple: z=0, x>=0, y>=0 *)
      val subCone = C.fromRays (3, [qv [1, 0, 0], qv [0, 1, 0]])
      val subDual = C.dual subCone
      (* Square pyramid cone in Q^3: non-simplicial, Gorenstein (index 1) *)
      val pyr = C.fromIntRays (3, [iv [0, 0, 1], iv [1, 0, 1], iv [0, 1, 1], iv [1, 1, 1]])
      (* Non-Gorenstein Q-Gorenstein cone: 1/2(1,1,1) in 3D: rays (1,0,0),(0,1,0),(1,1,2) -> u=(1,1,0)?
         Wait: (1,1,0).(1,0,0)=1, (1,1,0).(0,1,0)=1, (1,1,0).(1,1,2)=2 <> 1! Solve u=(1,1,-1/2) -> index = 2! *)
      val cqs2 = C.fromIntRays (3, [iv [1, 0, 0], iv [0, 1, 0], iv [1, 1, 2]])
      (* Cone with rays (1,0,0), (0,1,0), (0,0,1), (1,1,2): NOT Q-Gorenstein! *)
      val nonQGor = C.fromIntRays (3, [iv [1, 0, 0], iv [0, 1, 0], iv [0, 0, 1], iv [1, 1, 2]])
      val z3 = C.zero 3
    in
      Expect.eq Bool.toString ("orth3-pointed", true, fn () => C.isPointed orth3);
      Expect.eq Bool.toString ("orth3-smooth", true, fn () => C.isSmooth orth3);
      Expect.eq Bool.toString ("orth3-gorenstein", true, fn () => C.isGorenstein orth3);
      Expect.eq Bool.toString ("orth3-self-dual", true, fn () => C.dual orth3 = orth3);
      Expect.eq Int.toString ("quad-rays-pruned", 2, fn () => List.length (C.minimalRays cQuad));
      Expect.eq Bool.toString ("quad-dual-involution", true, fn () => C.dual cDual = cQuad);
      Expect.eq Bool.toString ("halfPlane-V-eq-H", true, fn () => halfPlane = halfPlaneH);
      Expect.eq Bool.toString ("halfPlane-not-pointed", false, fn () => C.isPointed halfPlane);
      Expect.eq Int.toString ("halfPlane-linDim", 1, fn () => C.linealityDim halfPlane);
      Expect.eq Int.toString ("halfPlane-dim", 2, fn () => C.dimension halfPlane);
      Expect.eq Int.toString ("subCone-dim", 2, fn () => C.dimension subCone);
      Expect.eq Bool.toString ("subCone-full", false, fn () => C.isFullDimensional subCone);
      Expect.eq Bool.toString ("subCone-smooth", true, fn () => C.isSmooth subCone);
      Expect.eq Bool.toString ("subCone-dual-inv", true, fn () => C.dual subDual = subCone);
      Expect.eq Int.toString ("subDual-linDim", 1, fn () => C.linealityDim subDual);
      Expect.eq Bool.toString ("pyr-not-simplicial", false, fn () => C.isSimplicial pyr);
      Expect.eq Bool.toString ("pyr-not-smooth", false, fn () => C.isSmooth pyr);
      Expect.eq Bool.toString ("pyr-gorenstein", true, fn () => C.isGorenstein pyr);
      Expect.eq (fn SOME x => IntInf.toString x | NONE => "NONE") ("pyr-index", SOME (z 1), fn () => C.index pyr);
      Expect.eq intListShow ("pyr-fvec", [4, 4], fn () => C.fVector pyr);
      Expect.eq Int.toString ("pyr-tri-count", 2, fn () => List.length (C.triangulation pyr));
      Expect.eq Bool.toString ("cqs2-simplicial", true, fn () => C.isSimplicial cqs2);
      Expect.eq Bool.toString ("cqs2-not-smooth", false, fn () => C.isSmooth cqs2);
      Expect.eq Bool.toString ("cqs2-not-gorenstein", false, fn () => C.isGorenstein cqs2);
      Expect.eq (fn SOME x => IntInf.toString x | NONE => "NONE") ("cqs2-index", SOME (z 2), fn () => C.index cqs2);
      Expect.eq (fn SOME x => IntInf.toString x | NONE => "NONE") ("nonQGor-index", NONE, fn () => C.index nonQGor);
      Expect.eq Bool.toString ("pyr-contains-center", true, fn () => C.interiorContains (pyr, qvf [(1, 2), (1, 2), (1, 1)]));
      Expect.eq Bool.toString ("pyr-bdy-not-int", false, fn () => C.interiorContains (pyr, qv [0, 0, 1]));
      Expect.eq Bool.toString ("pyr-contains-ray", true, fn () => C.contains (pyr, qv [0, 0, 1]));
      Expect.eq Bool.toString ("zero-cone-pointed", true, fn () => C.isPointed z3);
      Expect.eq Int.toString ("zero-cone-dim", 0, fn () => C.dimension z3);
      (* Intersection and sum duality: (C1 cap C2)^* = C1^* + C2^* *)
      let
        val c1 = C.fromIntRays (3, [iv [1, 0, 0], iv [0, 1, 0], iv [0, 0, 1]])
        val c2 = C.fromIntRays (3, [iv [1, 1, 0], iv [~1, 1, 0], iv [0, 0, 1]])
        val inter = C.intersection (c1, c2)
        val sumDual = C.sum (C.dual c1, C.dual c2)
      in
        Expect.eq Bool.toString ("cone-inter-sum-duality", true, fn () => C.dual inter = sumDual)
      end;
      (* Non-pointed zGenerators *)
      let
        val zgens = C.zGenerators halfPlane
      in
        Expect.eq Int.toString ("halfPlane-zgens-count", 3, fn () => List.length zgens);
        Expect.eq Bool.toString ("halfPlane-zgens-all-in", true,
          fn () => List.all (fn v => C.contains (halfPlane, Vector.map R.fromIntInf v)) zgens)
      end
    end

  (* ---- 2. Normaliz 3.10.2 Live-Oracle Cross-Check for Hilbert Bases ---- *)
  fun testNormalizHilbertBases () =
    let
      val cases : (string * int * int list list * int list list) list = [
        ("2d_1_3", 2, [[1, 0], [1, 3]], [[1, 0], [1, 1], [1, 2], [1, 3]]),
        ("2d_2_3", 2, [[1, 0], [2, 3]], [[1, 0], [1, 1], [2, 3]]),
        ("2d_3_5", 2, [[1, 0], [3, 5]], [[1, 0], [1, 1], [2, 3], [3, 5]]),
        ("2d_21_14", 2, [[2, 1], [1, 4]], [[1, 1], [1, 2], [1, 3], [1, 4], [2, 1]]),
        ("2d_7_11", 2, [[1, 0], [7, 11]], [[1, 0], [1, 1], [2, 3], [7, 11]]),
        ("2d_997_1000", 2, [[1, 0], [997, 1000]], [[1, 0], [1, 1], [333, 334], [665, 667], [997, 1000]]),
        ("3d_112", 3, [[1, 0, 0], [0, 1, 0], [1, 1, 2]], [[0, 1, 0], [1, 0, 0], [1, 1, 1], [1, 1, 2]]),
        ("3d_113", 3, [[1, 0, 0], [0, 1, 0], [1, 1, 3]], [[0, 1, 0], [1, 0, 0], [1, 1, 1], [1, 1, 2], [1, 1, 3]]),
        ("3d_125", 3, [[1, 0, 0], [0, 1, 0], [1, 2, 5]],
          [[0, 1, 0], [1, 0, 0], [1, 1, 1], [1, 1, 2], [1, 2, 3], [1, 2, 4], [1, 2, 5]]),
        ("3d_pyramid", 3, [[0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1]],
          [[0, 0, 1], [0, 1, 1], [1, 0, 1], [1, 1, 1]]),
        ("3d_pyramid2", 3, [[0, 0, 1], [2, 0, 1], [0, 2, 1], [2, 2, 1]],
          [[0, 0, 1], [0, 1, 1], [0, 2, 1], [1, 0, 1], [1, 1, 1], [1, 2, 1], [2, 0, 1], [2, 1, 1], [2, 2, 1]]),
        ("3d_pent", 3, [[1, 0, 1], [0, 1, 1], [~1, 1, 1], [~1, 0, 1], [0, ~1, 1]],
          [[~1, 0, 1], [~1, 1, 1], [0, ~1, 1], [0, 0, 1], [0, 1, 1], [1, 0, 1]]),
        ("4d_cqs2", 4, [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [1, 1, 1, 2]],
          [[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [1, 1, 1, 1], [1, 1, 1, 2]]),
        ("sub_2d_in_3d", 3, [[1, 0, 0], [1, 2, 2]], [[1, 0, 0], [1, 1, 1], [1, 2, 2]])
      ]
    in
      List.app (fn (name, d, rays, expected) =>
        let
          val cone = C.fromIntRays (d, List.map iv rays)
          val expVecs = List.map iv expected
        in
          Expect.eq zVecListShow ("normaliz-hb-" ^ name, expVecs, fn () => C.hilbertBasis cone)
        end) cases
    end

  (* ---- 3. Polyhedral Fans & Star Subdivision ---- *)
  fun testFans () =
    let
      (* Complete smooth fan of P^2: rays (1,0), (0,1), (-1,-1) *)
      val r0 = iv [1, 0]
      val r1 = iv [0, 1]
      val r2 = iv [~1, ~1]
      val c01 = C.fromIntRays (2, [r0, r1])
      val c12 = C.fromIntRays (2, [r1, r2])
      val c20 = C.fromIntRays (2, [r2, r0])
      val fanP2 = C.fan (2, [c01, c12, c20])
      (* Blowup P^2 at a torus-fixed point: star subdivide along (1,1) -> Hirzebruch F_1 *)
      val fanBl1 = C.starSubdivision (fanP2, iv [1, 1])
      (* Incomplete fan (missing c20) *)
      val incomplete = C.fan (2, [c01, c12])
      (* Singular fan P(1,1,2) resolved by star subdivision along (0,-1) *)
      val s0 = C.fromIntRays (2, [iv [1, 0], iv [0, 1]])
      val s1 = C.fromIntRays (2, [iv [0, 1], iv [~1, ~2]])
      val s2 = C.fromIntRays (2, [iv [~1, ~2], iv [1, 0]])
      val fanP112 = C.fan (2, [s0, s1, s2])
      val fanResolved = C.starSubdivision (fanP112, iv [0, ~1])
      (* Normal fan of centered 3-cube = face fan of 3-octahedron (8 smooth cones) *)
      val nfCube = P.normalFan (P.centeredCube 3)
    in
      Expect.eq Bool.toString ("fanP2-complete", true, fn () => C.isCompleteFan fanP2);
      Expect.eq Bool.toString ("fanP2-smooth", true, fn () => C.isSmoothFan fanP2);
      Expect.eq Bool.toString ("fanP2-simplicial", true, fn () => C.isSimplicialFan fanP2);
      Expect.eq Int.toString ("fanP2-rays", 3, fn () => List.length (C.fanRays fanP2));
      Expect.eq Int.toString ("fanP2-dim1", 3, fn () => List.length (C.fanConesOfDim (fanP2, 1)));
      Expect.eq Int.toString ("fanBl1-maxCones", 4, fn () => List.length (C.fanMaximalCones fanBl1));
      Expect.eq Bool.toString ("fanBl1-complete", true, fn () => C.isCompleteFan fanBl1);
      Expect.eq Bool.toString ("fanBl1-smooth", true, fn () => C.isSmoothFan fanBl1);
      Expect.eq Bool.toString ("incomplete-not-complete", false, fn () => C.isCompleteFan incomplete);
      Expect.eq Bool.toString ("fanP112-complete", true, fn () => C.isCompleteFan fanP112);
      Expect.eq Bool.toString ("fanP112-not-smooth", false, fn () => C.isSmoothFan fanP112);
      Expect.eq Bool.toString ("fanP112-resolved-smooth", true, fn () => C.isSmoothFan fanResolved);
      Expect.eq Bool.toString ("fanP112-resolved-complete", true, fn () => C.isCompleteFan fanResolved);
      Expect.eq Int.toString ("nfCube-maxCones", 8, fn () => List.length (C.fanMaximalCones nfCube));
      Expect.eq Bool.toString ("nfCube-complete", true, fn () => C.isCompleteFan nfCube);
      Expect.eq Bool.toString ("nfCube-smooth", true, fn () => C.isSmoothFan nfCube);
      (* Invalid fan: overlapping cones not meeting in a common face *)
      expectMathError ("fan-invalid-overlap", MathError.Domain, fn () =>
        C.fan (2, [C.fromIntRays (2, [iv [1, 0], iv [0, 1]]),
                   C.fromIntRays (2, [iv [1, 1], iv [~1, 1]])]))
    end

  (* ---- 4. Polymake 4.11 Live-Oracle Cross-Check: All 16 2D Reflexive Polygons ---- *)
  fun testAll16ReflexivePolygons () =
    let
      (* (id, verts, lvol, pts, smooth, ehrhart, hStar) directly from Polymake 4.11 *)
      val oracle : (int * int * int * int * bool * (int * int) list * int list) list = [
        (1,  3, 3,  4, false, [(1,1),(3,2),(3,2)], [1,1,1]),
        (2,  3, 4,  5, false, [(1,1),(2,1),(2,1)], [1,2,1]),
        (3,  4, 4,  5, false, [(1,1),(2,1),(2,1)], [1,2,1]),
        (4,  4, 4,  5, false, [(1,1),(2,1),(2,1)], [1,2,1]),
        (5,  4, 5,  6, false, [(1,1),(5,2),(5,2)], [1,3,1]),
        (6,  5, 5,  6, false, [(1,1),(5,2),(5,2)], [1,3,1]),
        (7,  3, 6,  7, false, [(1,1),(3,1),(3,1)], [1,4,1]),
        (8,  4, 6,  7, false, [(1,1),(3,1),(3,1)], [1,4,1]),
        (9,  5, 6,  7, false, [(1,1),(3,1),(3,1)], [1,4,1]),
        (10, 6, 6,  7, true,  [(1,1),(3,1),(3,1)], [1,4,1]),
        (11, 4, 7,  8, false, [(1,1),(7,2),(7,2)], [1,5,1]),
        (12, 5, 7,  8, true,  [(1,1),(7,2),(7,2)], [1,5,1]),
        (13, 3, 8,  9, false, [(1,1),(4,1),(4,1)], [1,6,1]),
        (14, 4, 8,  9, true,  [(1,1),(4,1),(4,1)], [1,6,1]),
        (15, 4, 8,  9, true,  [(1,1),(4,1),(4,1)], [1,6,1]),
        (16, 3, 9, 10, true,  [(1,1),(9,2),(9,2)], [1,7,1])
      ]
    in
      List.app (fn (k, expV, expLvol, expPts, expSmooth, expEhr, expHstar) =>
        let
          val tag = "refl2d-" ^ Int.toString k
          val p = P.reflexivePolygon k
          val d = P.polar p
          val bdyP = List.length (P.boundaryPoints p)
          val bdyD = List.length (P.boundaryPoints d)
        in
          Expect.eq intListShow (tag ^ "-fvec", [expV, expV], fn () => P.fVector p);
          Expect.eq R.toString (tag ^ "-lvol", q expLvol, fn () => P.normalizedVolume p);
          Expect.eq R.toString (tag ^ "-vol", qf (expLvol, 2), fn () => P.volume p);
          Expect.eq Int.toString (tag ^ "-pts", expPts, fn () => List.length (P.points p));
          Expect.eq Int.toString (tag ^ "-int", 1, fn () => List.length (P.interiorPoints p));
          Expect.eq Bool.toString (tag ^ "-refl", true, fn () => P.isReflexive p);
          Expect.eq Bool.toString (tag ^ "-canon", true, fn () => P.isCanonical p);
          Expect.eq Bool.toString (tag ^ "-smooth", expSmooth, fn () => P.isSmooth p);
          Expect.eq Bool.toString (tag ^ "-polar-inv", true, fn () => P.polar d = p);
          (* Poonen-Rodriguez-Villegas Twelve Theorem: |bdy P| + |bdy P^o| = 12 *)
          Expect.eq Int.toString (tag ^ "-twelve-thm", 12, fn () => bdyP + bdyD);
          Expect.eq qVecShow (tag ^ "-ehrhart", qvf expEhr, fn () => P.ehrhartPolynomial p);
          Expect.eq zVecShow (tag ^ "-hstar", iv expHstar, fn () => P.hStarVector p)
        end) oracle
    end

  (* ---- 5. Polymake 4.11 Live-Oracle Cross-Check: 3D/4D Polytopes, Reeve, Permutohedra, Cyclic ---- *)
  fun testHigherDimPolytopes () =
    let
      (* All 6 built-in 3D reflexive polytopes *)
      val r3Oracles : (int * int list * int * int * bool * (int * int) list * int list) list = [
        (1, [4, 6, 4],   4,  5, false, [(1,1),(7,3),(1,1),(2,3)],   [1, 1, 1, 1]),
        (2, [4, 6, 4],  64, 35, true,  [(1,1),(22,3),(16,1),(32,3)], [1, 31, 31, 1]),
        (3, [6, 12, 8],  8,  7, false, [(1,1),(8,3),(2,1),(4,3)],   [1, 3, 3, 1]),
        (4, [8, 12, 6], 48, 27, true,  [(1,1),(6,1),(12,1),(8,1)],  [1, 23, 23, 1]),
        (5, [4, 6, 4],   6,  6, false, [(1,1),(5,2),(3,2),(1,1)],   [1, 2, 2, 1]),
        (6, [6, 9, 5],  18, 12, false, [(1,1),(7,2),(9,2),(3,1)],   [1, 8, 8, 1])
      ]
      val () =
        List.app (fn (k, expF, expLvol, expPts, expSmooth, expEhr, expHstar) =>
          let
            val tag = "refl3d-" ^ Int.toString k
            val p = P.reflexivePolytope3D k
          in
            Expect.eq intListShow (tag ^ "-fvec", expF, fn () => P.fVector p);
            Expect.eq R.toString (tag ^ "-lvol", q expLvol, fn () => P.normalizedVolume p);
            Expect.eq Int.toString (tag ^ "-pts", expPts, fn () => List.length (P.points p));
            Expect.eq Int.toString (tag ^ "-int", 1, fn () => List.length (P.interiorPoints p));
            Expect.eq Bool.toString (tag ^ "-refl", true, fn () => P.isReflexive p);
            Expect.eq Bool.toString (tag ^ "-smooth", expSmooth, fn () => P.isSmooth p);
            Expect.eq qVecShow (tag ^ "-ehrhart", qvf expEhr, fn () => P.ehrhartPolynomial p);
            Expect.eq zVecShow (tag ^ "-hstar", iv expHstar, fn () => P.hStarVector p)
          end) r3Oracles

      (* Terminal vs Canonical test: P^3 simplex (#1) and 3-octahedron (#3) are terminal; 3-cube (#4) is canonical but NOT terminal *)
      val () = (
        Expect.eq Bool.toString ("refl3d-1-terminal", true, fn () => P.isTerminal (P.reflexivePolytope3D 1));
        Expect.eq Bool.toString ("refl3d-3-terminal", true, fn () => P.isTerminal (P.reflexivePolytope3D 3));
        Expect.eq Bool.toString ("refl3d-4-not-terminal", false, fn () => P.isTerminal (P.reflexivePolytope3D 4));
        Expect.eq Bool.toString ("refl3d-4-canonical", true, fn () => P.isCanonical (P.reflexivePolytope3D 4));
        Expect.eq Bool.toString ("refl3d-1-2-polar", true, fn () => P.polar (P.reflexivePolytope3D 1) = P.reflexivePolytope3D 2);
        Expect.eq Bool.toString ("refl3d-3-4-polar", true, fn () => P.polar (P.reflexivePolytope3D 3) = P.reflexivePolytope3D 4)
      )

      (* Reeve tetrahedra h = 1, 2, 3, 5 *)
      val reeveOracles : (int * bool * (int * int) list * int list) list = [
        (1, true,  [(1,1),(11,6),(1,1),(1,6)], [1, 0, 0, 0]),
        (2, false, [(1,1),(5,3),(1,1),(1,3)],  [1, 0, 1, 0]),
        (3, false, [(1,1),(3,2),(1,1),(1,2)],  [1, 0, 2, 0]),
        (5, false, [(1,1),(7,6),(1,1),(5,6)],  [1, 0, 4, 0])
      ]
      val () =
        List.app (fn (h, expSmooth, expEhr, expHstar) =>
          let
            val tag = "reeve-" ^ Int.toString h
            val p = P.fromIntVertices (3, [iv [0, 0, 0], iv [1, 0, 0], iv [0, 1, 0], iv [1, 1, h]])
            val ehr = P.ehrhartPolynomial p
          in
            Expect.eq intListShow (tag ^ "-fvec", [4, 6, 4], fn () => P.fVector p);
            Expect.eq R.toString (tag ^ "-lvol", q h, fn () => P.normalizedVolume p);
            Expect.eq Int.toString (tag ^ "-pts", 4, fn () => List.length (P.points p));
            Expect.eq Int.toString (tag ^ "-int", 0, fn () => List.length (P.interiorPoints p));
            Expect.eq Bool.toString (tag ^ "-smooth", expSmooth, fn () => P.isSmooth p);
            Expect.eq qVecShow (tag ^ "-ehrhart", qvf expEhr, fn () => ehr);
            Expect.eq zVecShow (tag ^ "-hstar", iv expHstar, fn () => P.hStarVector p);
            (* Cross-check 2nd dilate point count directly against Ehrhart polynomial! *)
            Expect.eq R.toString (tag ^ "-dilate2-match",
              R.fromIntInf (P.countDilate (p, z 2)),
              fn () => P.evalEhrhart (ehr, z 2))
          end) reeveOracles

      (* Permutohedra Pi_3 (2D in Q^3) and Pi_4 (3D in Q^4) *)
      val pi3 = P.permutohedron 3
      val pi4 = P.permutohedron 4
      val () = (
        Expect.eq Int.toString ("pi3-dim", 2, fn () => P.dimension pi3);
        Expect.eq intListShow ("pi3-fvec", [6, 6], fn () => P.fVector pi3);
        Expect.eq R.toString ("pi3-lvol", q 6, fn () => P.normalizedVolume pi3);
        Expect.eq Int.toString ("pi3-pts", 7, fn () => List.length (P.points pi3));
        Expect.eq Bool.toString ("pi3-smooth", true, fn () => P.isSmooth pi3);
        Expect.eq qVecShow ("pi3-ehr", qvf [(1,1),(3,1),(3,1)], fn () => P.ehrhartPolynomial pi3);
        Expect.eq zVecShow ("pi3-hstar", iv [1, 4, 1], fn () => P.hStarVector pi3);

        Expect.eq Int.toString ("pi4-dim", 3, fn () => P.dimension pi4);
        Expect.eq intListShow ("pi4-fvec", [24, 36, 14], fn () => P.fVector pi4);
        Expect.eq R.toString ("pi4-lvol", q 96, fn () => P.normalizedVolume pi4);
        Expect.eq Int.toString ("pi4-pts", 38, fn () => List.length (P.points pi4));
        Expect.eq Int.toString ("pi4-int", 6, fn () => List.length (P.interiorPoints pi4));
        Expect.eq Bool.toString ("pi4-simple", true, fn () => P.isSimple pi4);
        Expect.eq Bool.toString ("pi4-smooth", true, fn () => P.isSmooth pi4);
        Expect.eq qVecShow ("pi4-ehr", qvf [(1,1),(6,1),(15,1),(16,1)], fn () => P.ehrhartPolynomial pi4);
        Expect.eq zVecShow ("pi4-hstar", iv [1, 34, 55, 6], fn () => P.hStarVector pi4)
      )

      (* 4D cross-polytope, 4D hypercube, 4D simplex, cyclic polytopes C(6,3) & C(7,4) *)
      val cr4 = P.crossPolytope 4
      val cb4 = P.hypercube 4
      val cyc63 = P.cyclicPolytope (6, 3)
      val cyc74 = P.cyclicPolytope (7, 4)
      val () = (
        Expect.eq intListShow ("cross4-fvec", [8, 24, 32, 16], fn () => P.fVector cr4);
        Expect.eq R.toString ("cross4-vol", qf (2, 3), fn () => P.volume cr4);
        Expect.eq R.toString ("cross4-lvol", q 16, fn () => P.normalizedVolume cr4);
        Expect.eq Int.toString ("cross4-pts", 9, fn () => List.length (P.points cr4));
        Expect.eq Bool.toString ("cross4-refl", true, fn () => P.isReflexive cr4);
        Expect.eq Bool.toString ("cross4-simplicial", true, fn () => P.isSimplicial cr4);
        Expect.eq qVecShow ("cross4-ehr", qvf [(1,1),(8,3),(10,3),(4,3),(2,3)], fn () => P.ehrhartPolynomial cr4);
        Expect.eq zVecShow ("cross4-hstar", iv [1, 4, 6, 4, 1], fn () => P.hStarVector cr4);

        Expect.eq intListShow ("cube4-fvec", [16, 32, 24, 8], fn () => P.fVector cb4);
        Expect.eq R.toString ("cube4-vol", q 1, fn () => P.volume cb4);
        Expect.eq R.toString ("cube4-lvol", q 24, fn () => P.normalizedVolume cb4);
        Expect.eq Int.toString ("cube4-pts", 16, fn () => List.length (P.points cb4));
        Expect.eq Bool.toString ("cube4-simple", true, fn () => P.isSimple cb4);
        Expect.eq Bool.toString ("cube4-smooth", true, fn () => P.isSmooth cb4);
        Expect.eq qVecShow ("cube4-ehr", qvf [(1,1),(4,1),(6,1),(4,1),(1,1)], fn () => P.ehrhartPolynomial cb4);
        Expect.eq zVecShow ("cube4-hstar", iv [1, 11, 11, 1, 0], fn () => P.hStarVector cb4);

        Expect.eq intListShow ("cyc63-fvec", [6, 12, 8], fn () => P.fVector cyc63);
        Expect.eq Bool.toString ("cyc63-simplicial", true, fn () => P.isSimplicial cyc63);
        Expect.eq intListShow ("cyc74-fvec", [7, 21, 28, 14], fn () => P.fVector cyc74);
        Expect.eq Bool.toString ("cyc74-simplicial", true, fn () => P.isSimplicial cyc74);
        Expect.eq Bool.toString ("cyc74-euler", true, fn () => eulerPoincareOk (4, P.fVector cyc74))
      )
    in
      ()
    end

  (* ---- 6. Operations: Minkowski sum, intersection, rational polytope, regular triangulation, hook ---- *)
  fun testPolytopeOpsAndHook () =
    let
      val tri = P.simplex 2
      val sq = P.hypercube 2
      val msum = P.minkowskiSum (tri, sq)
      (* Minkowski sum of triangle conv{(0,0),(1,0),(0,1)} and unit square [0,1]^2:
         pentagon with vertices (0,0),(2,0),(2,1),(1,2),(0,2), area = 1/2 + 1 + 1 + 1 = 7/2 *)
      val pA = P.hypercube 3
      val pB = P.translate (pA, qvf [(1, 2), (1, 2), (1, 2)])
      val inter = P.intersection (pA, pB)
      (* Intersection of [0,1]^3 and [1/2, 3/2]^3 is [1/2, 1]^3, volume 1/8, NOT lattice *)
      (* Regular triangulation of unit square with generic weights vs flat weights *)
      val w1 = Vector.fromList [q 0, q 1, q 1, q 0]
      val w2 = Vector.fromList [q 1, q 0, q 0, q 1]
      val rt1 = P.regularTriangulation (sq, w1)
      val rt2 = P.regularTriangulation (sq, w2)
      val rtFlat = P.regularTriangulation (sq, Vector.fromList [q 0, q 0, q 0, q 0])
      (* Pure polytope_hook matching MathTables.polytope_hook *)
      fun myHook (dim, id) =
        if dim = 2 andalso id = 42 then
          SOME (Vector.fromList [iv [0, 0], iv [2, 0], iv [0, 2]])
        else NONE
      val hooked = P.fromHook myHook (2, 42)
      val hookedMiss = P.fromHook myHook (2, 99)
      (* Empty & 0-dim edge cases *)
      val emp2 = P.empty 2
      val pt3 = P.fromIntVertices (3, [iv [2, ~1, 5]])
    in
      Expect.eq intListShow ("msum-fvec", [5, 5], fn () => P.fVector msum);
      Expect.eq R.toString ("msum-vol", qf (7, 2), fn () => P.volume msum);
      Expect.eq R.toString ("inter-vol", qf (1, 8), fn () => P.volume inter);
      Expect.eq Bool.toString ("inter-not-lattice", false, fn () => P.isLatticePolytope inter);
      Expect.eq Int.toString ("inter-pts", 1, fn () => List.length (P.points inter)); (* only (1,1,1)! *)
      expectMathError ("non-lattice-ehrhart", MathError.Domain, fn () => P.ehrhartPolynomial inter);
      Expect.eq Int.toString ("rt1-simplices", 2, fn () => List.length rt1);
      Expect.eq Int.toString ("rt2-simplices", 2, fn () => List.length rt2);
      Expect.eq Bool.toString ("rt1-differs-rt2", true, fn () => rt1 <> rt2);
      Expect.eq Int.toString ("rtFlat-simplices", 2, fn () => List.length rtFlat);
      Expect.eq Bool.toString ("hook-found", true, fn () => Option.isSome hooked);
      Expect.eq R.toString ("hook-vol", q 2, fn () => P.volume (Option.valOf hooked));
      Expect.eq Bool.toString ("hook-miss", true, fn () => not (Option.isSome hookedMiss));
      Expect.eq Int.toString ("empty-dim", ~1, fn () => P.dimension emp2);
      Expect.eq Bool.toString ("empty-isEmpty", true, fn () => P.isEmpty emp2);
      Expect.eq Int.toString ("pt3-dim", 0, fn () => P.dimension pt3);
      Expect.eq intListShow ("pt3-fvec", [], fn () => P.fVector pt3);
      Expect.eq R.toString ("pt3-vol", q 1, fn () => P.volume pt3);
      Expect.eq qVecShow ("pt3-ehr", qvf [(1, 1)], fn () => P.ehrhartPolynomial pt3)
    end

  (* ---- 7. Unbounded Polyhedra, Recession Cone, Projection (DD vs Fourier-Motzkin) ---- *)
  fun testPolyhedron () =
    let
      (* Unbounded 3D polyhedron: x >= 1, y >= 0, z >= 0, x + y <= 4 (unbounded in +z) *)
      val h1 = H.fromHRep {
        ambientDim = 3,
        inequalities = [
          {normal = qv [1, 0, 0], bound = q 1},
          {normal = qv [0, 1, 0], bound = q 0},
          {normal = qv [0, 0, 1], bound = q 0},
          {normal = qv [~1, ~1, 0], bound = q (~4)}
        ],
        equations = []
      }
      val rc = H.recessionCone h1
      val projDD = H.projection (h1, [0, 1])
      val projFM = H.projectFourierMotzkin (h1, [0, 1])
      (* Polyhedron with lineality: strip 0 <= x + y <= 2 in Q^2 *)
      val strip = H.fromHRep {
        ambientDim = 2,
        inequalities = [
          {normal = qv [1, 1], bound = q 0},
          {normal = qv [~1, ~1], bound = q (~2)}
        ],
        equations = []
      }
      (* Unbounded + polytope Minkowski sum *)
      val rayPosX = H.fromVRep {ambientDim = 2, vertices = [qv [0, 0]], rays = [qv [1, 0]], lineality = []}
      val sqH = H.fromPolytope (P.hypercube 2)
      val sumH = H.minkowskiSum (sqH, rayPosX)
      (* Bounded polyhedron -> integer points *)
      val bnd = H.intersection (h1, H.halfspace {normal = qv [0, 0, ~1], bound = q (~2)})
    in
      Expect.eq Bool.toString ("h1-unbounded", false, fn () => H.isBounded h1);
      Expect.eq Int.toString ("h1-verts", 3, fn () => List.length (H.vertices h1));
      Expect.eq zVecListShow ("h1-rays", [iv [0, 0, 1]], fn () => H.rays h1);
      Expect.eq Int.toString ("h1-recession-dim", 1, fn () => C.dimension rc);
      Expect.eq Bool.toString ("proj-DD-eq-FM", true, fn () => projDD = projFM);
      Expect.eq Bool.toString ("proj-bounded", true, fn () => H.isBounded projDD);
      Expect.eq Int.toString ("proj-verts", 3, fn () => List.length (H.vertices projDD));
      Expect.eq Bool.toString ("h1-toPolytope-NONE", true, fn () => not (Option.isSome (H.toPolytopeOpt h1)));
      Expect.eq Int.toString ("strip-lin-len", 1, fn () => List.length (H.lineality strip));
      Expect.eq Bool.toString ("strip-contains", true, fn () => H.contains (strip, qv [10, ~9]));
      Expect.eq Bool.toString ("strip-not-contains", false, fn () => H.contains (strip, qv [10, ~7]));
      Expect.eq Bool.toString ("sumH-contains-far", true, fn () => H.contains (sumH, qv [100, 1]));
      Expect.eq Bool.toString ("sumH-not-contains-neg", false, fn () => H.contains (sumH, qv [~1, 0]));
      Expect.eq Bool.toString ("bnd-bounded", true, fn () => H.isBounded bnd);
      (* Slice in (x,y): x in 1..4, y in 0..4-x -> 4+3+2+1 = 10 pts; z in 0..2 -> 30 integer pts! *)
      Expect.eq Int.toString ("bnd-int-pts", 30, fn () => List.length (H.integerPointsBounded bnd));
      expectMathError ("unbounded-int-pts", MathError.Domain, fn () => H.integerPointsBounded h1);
      expectMathError ("unbounded-polytope-fromH", MathError.Domain, fn () =>
        P.fromHalfspaces {ambientDim = 2, inequalities = [{normal = qv [1, 0], bound = q 0}], equations = []})
    end

  (* ---- 8. Budget / 16 MiB Bomb Bounds ---- *)
  fun testBudgetBombs () =
    let
      val tinyBudget : B.t = {
        math = MathBudget.strict16MiB,
        maxVertices = 10,
        maxFacets = 10,
        maxLatticePoints = 15,
        maxHilbertBasis = 5,
        maxBranchNodes = 10
      }
    in
      (* 1. Vertex explosion bomb: 4-cube has 16 vertices > maxVertices 10 *)
      expectMathError ("bomb-vertices", MathError.Budget, fn () =>
        let
          val ineqs =
            List.concat (List.tabulate (4, fn i =>
              [{normal = Vector.tabulate (4, fn j => if i = j then R.one else R.zero), bound = R.zero},
               {normal = Vector.tabulate (4, fn j => if i = j then R.~ R.one else R.zero), bound = R.~ R.one}]))
        in
          P.fromHalfspacesWithBudget tinyBudget {ambientDim = 4, inequalities = ineqs, equations = []}
        end);
      (* 2. Facet explosion bomb: 4-cross-polytope has 16 facets > maxFacets 10 *)
      expectMathError ("bomb-facets", MathError.Budget, fn () =>
        let
          val pos = List.tabulate (4, fn i => Vector.tabulate (4, fn j => if i = j then z 1 else z 0))
          val neg = List.tabulate (4, fn i => Vector.tabulate (4, fn j => if i = j then z (~1) else z 0))
        in
          P.fromIntVerticesWithBudget tinyBudget (4, pos @ neg)
        end);
      (* 3. Lattice point bomb: 5 * [0,1]^2 has 36 > 15 points *)
      expectMathError ("bomb-lattice-points", MathError.Budget, fn () =>
        P.pointsWithBudget tinyBudget (P.dilate (P.hypercube 2, q 5)));
      (* 4. Hilbert basis bomb: cone((1,0), (1, 10000)) has 10001 HB elements > 5 *)
      expectMathError ("bomb-hilbert-2d", MathError.Budget, fn () =>
        C.hilbertBasisWithBudget tinyBudget (C.fromIntRays (2, [iv [1, 0], iv [1, 10000]])));
      (* 5. 3D parallelepiped determinant bomb: det = 1000000 immediately halts in O(1) *)
      expectMathError ("bomb-hilbert-3d-det", MathError.Budget, fn () =>
        C.hilbertBasisWithBudget B.strict16MiB
          (C.fromIntRays (3, [iv [1, 0, 0], iv [0, 1, 0], iv [1, 1, 1000000]])))
    end

  val () = (
    testConeCore ();
    testNormalizHilbertBases ();
    testFans ();
    testAll16ReflexivePolygons ();
    testHigherDimPolytopes ();
    testPolytopeOpsAndHook ();
    testPolyhedron ();
    testBudgetBombs ();
    print ("PASS: PolytopeTest (all Cone/Polytope/Polyhedron/Normaliz/Polymake/Budget checks passed)\n")
  )
end
