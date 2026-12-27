(* libraries: test/unit test/property geom3d chem chem/io *)
(* QuickCheck property tests across lib/chem:
   1. Canonical SMILES permutation invariance.
   2. addHydrogens / removeHydrogens identity.
   3. CIP parity inversion under 3D coordinate reflection.
   4. Kabsch rigid-motion invariance.
   5. Niggli reduction unit-cell volume conservation.
   6. UFF and MMFF94 rigid translation/rotation energy invariance.
   7. Exact Rational.t stoichiometry atom and charge conservation. *)
structure ChemPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = SOME (0w20261221 : Word64.word),
        tests = cases,
        maxSize = 24,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  val sampleSmiles = Vector.fromList [
    "CCO",
    "CC(=O)O",
    "c1ccccc1",
    "c1ccc2ccccc2c1",
    "C[C@H](N)C(=O)O",
    "C/C=C/C",
    "C/C=C\\C",
    "CC(=O)Oc1ccccc1C(=O)O",
    "Cn1cnc2c1c(=O)n(C)c(=O)n2C",
    "c1ccncc1"
  ]

  fun permuteMol (mol0 : ChemMol.t, seed : int) : ChemMol.t =
    let
      val mol = ChemPerceive.kekulize {clearAromaticFlags = true} mol0
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val arr = Array.tabulate (n, fn i => i)
      fun swap (i, j) =
        let
          val a = Array.sub (arr, i)
          val b = Array.sub (arr, j)
        in
          Array.update (arr, i, b);
          Array.update (arr, j, a)
        end
      fun shuffle (i, s) =
        if i <= 1 then ()
        else
          let
            val s' = (s * 1103515245 + 12345) mod 1073741823
            val j = Int.abs s' mod i
          in
            swap (i - 1, j);
            shuffle (i - 1, s')
          end
      val () = shuffle (n, Int.abs seed + 7)
      val inv = Array.array (n, 0)
      val () = Array.appi (fn (newIdx, oldIdx) => Array.update (inv, oldIdx, newIdx)) arr
      val bld = ChemMol.Builder.new ()
      val () =
        let
          fun addA newIdx =
            if newIdx >= n then ()
            else
              let
                val oldIdx = Array.sub (arr, newIdx)
                val at = ChemMol.atom (mol, oldIdx)
                val at' = {
                  atomicNum = #atomicNum at,
                  formalCharge = #formalCharge at,
                  isotope = #isotope at,
                  explicitH = #explicitH at,
                  implicitH = #implicitH at,
                  radicals = #radicals at,
                  aromatic = #aromatic at,
                  hybridization = #hybridization at,
                  stereo = ChemMol.AtomStereoNone,
                  cip = NONE,
                  atomMap = #atomMap at,
                  props = #props at
                }
              in
                ignore (ChemMol.Builder.addAtom (bld, at'));
                addA (newIdx + 1)
              end
        in
          addA 0
        end
      val () =
        let
          fun addB bi =
            if bi >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, bi)
                val sNew = Array.sub (inv, #src bd)
                val dNew = Array.sub (inv, #dst bd)
                val saNew =
                  case #stereoAtoms bd of
                    NONE => NONE
                  | SOME (x, y) => SOME (Array.sub (inv, x), Array.sub (inv, y))
              in
                ignore (ChemMol.Builder.addBond (bld, {
                  src = sNew, dst = dNew, order = #order bd,
                  aromatic = #aromatic bd, conjugated = #conjugated bd,
                  stereo = #stereo bd, cip = NONE, dir = #dir bd, stereoAtoms = saNew
                }));
                addB (bi + 1)
              end
        in
          addB 0
        end
      val () =
        List.app (fn cf =>
          let
            val pts = Vector.tabulate (n, fn newIdx =>
              Vector.sub (#coords cf, Array.sub (arr, newIdx)))
          in
            ChemMol.Builder.setConformer (bld, {id = #id cf, is3d = #is3d cf, coords = pts})
          end) (ChemMol.conformers mol)
    in
      ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze bld)
    end

  fun propCanonicalSmilesPermInvariant () =
    let
      val gen = Gen.pair (Gen.elements sampleSmiles, Gen.intRange (1, 100000))
    in
      runProp ("chem-canonical-smiles-perm-invariant", 40,
        Prop.forAllGen (gen, fn (s, k) => s ^ ":" ^ Int.toString k) (fn (smi, seed) =>
          let
            val m = ChemSmiles.parse smi
            val c1 = ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false} m
            val mPerm = permuteMol (m, seed)
            val c2 = ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false} mPerm
          in
            Prop.holds (c1 = c2)
          end))
    end

  fun propAddRemoveHydrogensIdentity () =
    let
      val nonChiral = Vector.fromList [
        "CCO", "CC(=O)O", "c1ccccc1", "c1ccc2ccccc2c1",
        "C/C=C/C", "CC(=O)Oc1ccccc1C(=O)O", "Cn1cnc2c1c(=O)n(C)c(=O)n2C"
      ]
      val gen = Gen.elements nonChiral
    in
      runProp ("chem-add-remove-hydrogens-identity", 20,
        Prop.forAllGen (gen, fn s => s) (fn smi =>
          let
            val m = ChemSmiles.parse smi
            val withH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} m
            val round = ChemMol.removeHydrogens {keepChiral = true, keepIsotopes = true, keepMapped = true} withH
          in
            Prop.holds (
              ChemMol.atomCount round = ChemMol.atomCount m
              andalso ChemSmiles.toCanonicalSmiles round = ChemSmiles.toCanonicalSmiles m
            )
          end))
    end

  fun propCipReflectionInversion () =
    let
      val chiralSmiles = Vector.fromList [
        "C[C@H](N)C(=O)O",
        "C[C@@H](N)C(=O)O",
        "C[C@H](O)Cl",
        "CC[C@H](C)O"
      ]
      val gen = Gen.pair (Gen.elements chiralSmiles, Gen.intRange (1, 500))
    in
      runProp ("chem-cip-reflection-inversion", 25,
        Prop.forAllGen (gen, fn (s, k) => s ^ ":" ^ Int.toString k) (fn (smi, seed) =>
          let
            val mH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse smi)
            val bld = ChemMol.Builder.fromMol mH
            val n = ChemMol.atomCount mH
            fun clearSt i =
              if i >= n then ()
              else
                let val a = ChemMol.atom (mH, i)
                in
                  ChemMol.Builder.setAtom (bld, i, {
                    atomicNum = #atomicNum a, formalCharge = #formalCharge a,
                    isotope = #isotope a, explicitH = #explicitH a,
                    implicitH = #implicitH a, radicals = #radicals a,
                    aromatic = #aromatic a, hybridization = #hybridization a,
                    stereo = ChemMol.AtomStereoNone, cip = NONE,
                    atomMap = #atomMap a, props = #props a
                  });
                  clearSt (i + 1)
                end
            val () = clearSt 0
            val mClean = ChemMol.Builder.freeze bld
            val c3d = ChemGeom3d.embedConformer {
              seed = Word64.fromInt seed, enforceChirality = true, useTorsions = true
            } mH
            val m3d = ChemPerceive.assignStereochemistry (ChemMol.withConformer (mClean, {id = 0, is3d = true, coords = c3d}))
            val cRefl = Vector.map (fn p => Geom3d.pt3 (#x p, #y p, ~(#z p))) c3d
            val mRefl = ChemPerceive.assignStereochemistry (ChemMol.withConformer (mClean, {id = 0, is3d = true, coords = cRefl}))
            val flippedOk =
              List.all (fn i =>
                case (#cip (ChemMol.atom (m3d, i)), #cip (ChemMol.atom (mRefl, i))) of
                  (SOME ChemMol.CipR, SOME ChemMol.CipS) => true
                | (SOME ChemMol.CipS, SOME ChemMol.CipR) => true
                | (NONE, NONE) => true
                | _ => false) (List.tabulate (n, fn i => i))
          in
            Prop.holds flippedOk
          end))
    end

  fun propKabschInvariance () =
    let
      val gen = Gen.triple (
        Gen.intRange (~100, 100),
        Gen.intRange (~100, 100),
        Gen.intRange (1, 1000)
      )
      val baseCoords = ChemGeom3d.embedConformer {
        seed = 0w99, enforceChirality = true, useTorsions = true
      } (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")
    in
      runProp ("chem-kabsch-rigid-invariance", 30,
        Prop.forAllGen (gen, fn (tx, ty, ang) =>
          Int.toString tx ^ "," ^ Int.toString ty ^ "," ^ Int.toString ang) (fn (tx, ty, ang) =>
          let
            val axis = Geom3d.vec3 (1.0, 2.0, ~1.5)
            val rad = Real.fromInt ang * 0.01
            val shift = Geom3d.vec3 (Real.fromInt tx * 0.2, Real.fromInt ty * 0.2, 1.7)
            val moved = Vector.map (fn p =>
              Geom3d.add3 (Geom3d.rodriguesRotate3 {pivot = Geom3d.origin3, axis = axis, angleRad = rad} p, shift)) baseCoords
            val rmsd = ChemGeom3d.kabschRmsd (baseCoords, moved)
          in
            Prop.holds (rmsd < 1.0e~8)
          end))
    end

  fun propNiggliVolumeConservation () =
    let
      val gen = Gen.triple (
        Gen.intRange (1, 5),
        Gen.intRange (~4, 4),
        Gen.intRange (~4, 4)
      )
    in
      runProp ("chem-niggli-volume-conservation", 30,
        Prop.forAllGen (gen, fn (s, k1, k2) =>
          Int.toString s ^ "," ^ Int.toString k1 ^ "," ^ Int.toString k2) (fn (s, k1, k2) =>
          let
            val aLen = 3.0 + Real.fromInt s
            val cell : ChemCrystal.cell = {
              a = Geom3d.vec3 (aLen, 0.0, 0.0),
              b = Geom3d.vec3 (Real.fromInt k1 * 1.2, 4.5, 0.0),
              c = Geom3d.vec3 (Real.fromInt k2 * 1.1, 1.3, 5.2),
              periodic = (true, true, true)
            }
            val cr : ChemCrystal.crystal = {
              title = "skew", cell = cell, spaceGroup = NONE, hallNumber = NONE,
              sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.25, 0.25, 0.25), occupancy = 1.0, charge = 0.0}]
            }
            val red = ChemCrystal.niggliReduce {tol = 1.0e~5} cr
            val v0 = ChemCrystal.cellVolume cell
            val v1 = ChemCrystal.cellVolume (#cell red)
          in
            Prop.holds (approx (1.0e~6, v0, v1))
          end))
    end

  fun propForceFieldRigidInvariance () =
    let
      val etohH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CCO")
      val c0 = ChemGeom3d.embedConformer {seed = 0w55, enforceChirality = true, useTorsions = true} etohH
      val gen = Gen.triple (
        Gen.elements (Vector.fromList [ChemForceField.UFF, ChemForceField.MMFF94]),
        Gen.intRange (~50, 50),
        Gen.intRange (1, 360)
      )
      fun showKind ChemForceField.UFF = "UFF" | showKind ChemForceField.MMFF94 = "MMFF94"
    in
      runProp ("chem-ff-rigid-invariance", 30,
        Prop.forAllGen (gen, fn (k, t, a) => showKind k ^ ":" ^ Int.toString t ^ ":" ^ Int.toString a)
          (fn (kind, t, a) =>
            let
              val cfg = {kind = kind, nonbondedCutoff = NONE, restraints = []}
              val (e0, _) = ChemForceField.energyAndGrad cfg etohH c0
              val rad = Real.fromInt a * Math.pi / 180.0
              val shift = Geom3d.vec3 (Real.fromInt t * 0.3, ~1.2, 2.5)
              val c1 = Vector.map (fn p =>
                Geom3d.add3 (Geom3d.rodriguesRotate3 {pivot = Geom3d.origin3, axis = Geom3d.vec3 (1.0, ~1.0, 2.0), angleRad = rad} p, shift)) c0
              val (e1, _) = ChemForceField.energyAndGrad cfg etohH c1
            in
              Prop.holds (approx (1.0e~6, e0, e1))
            end))
    end

  fun propRationalStoichiometryConservation () =
    let
      (* Parametrized combustion C_n H_{2n+2} + O2 -> CO2 + H2O *)
      val gen = Gen.intRange (1, 10)
    in
      runProp ("chem-rational-stoichiometry-conservation", 10,
        Prop.forAllGen (gen, Int.toString) (fn n =>
          let
            val hCount = 2 * n + 2
            val reactants = [[(6, n), (1, hCount)], [(8, 2)]]
            val products = [[(6, 1), (8, 2)], [(1, 2), (8, 1)]]
            val res = ChemReaction.balanceEquation {
              reactants = reactants,
              products = products,
              reactantCharges = [0, 0],
              productCharges = [0, 0]
            }
            fun sumElem (z, specs, coeffs) =
              ListPair.foldl (fn (sp, c, acc) =>
                let val cnt = List.foldl (fn ((ez, ec), a) => if ez = z then a + ec else a) 0 sp
                in IntInf.+ (acc, IntInf.* (c, IntInf.fromInt cnt)) end)
                (IntInf.fromInt 0) (specs, coeffs)
            val rc = #reactantCoeffs res
            val pc = #productCoeffs res
          in
            Prop.holds (
              List.all (fn c => IntInf.> (c, IntInf.fromInt 0)) (rc @ pc)
              andalso sumElem (6, reactants, rc) = sumElem (6, products, pc)
              andalso sumElem (1, reactants, rc) = sumElem (1, products, pc)
              andalso sumElem (8, reactants, rc) = sumElem (8, products, pc)
            )
          end))
    end

  val tests =
    Test.describe "chem/props"
      [Test.it "canonical-smiles-perm-invariant" propCanonicalSmilesPermInvariant,
       Test.it "add-remove-hydrogens-identity" propAddRemoveHydrogensIdentity,
       Test.it "cip-reflection-inversion" propCipReflectionInversion,
       Test.it "kabsch-rigid-invariance" propKabschInvariance,
       Test.it "niggli-volume-conservation" propNiggliVolumeConservation,
       Test.it "ff-rigid-invariance" propForceFieldRigidInvariance,
       Test.it "rational-stoichiometry-conservation" propRationalStoichiometryConservation]
end

structure ChemPropsMain = Main (struct val name = "chem/props" val tests = ChemPropsTests.tests end)
val () = ChemPropsMain.main ()
