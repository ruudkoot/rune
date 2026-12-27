(* 3D molecular geometry measurements, dihedral driving, Z-matrix conversion,
   Kabsch and symmetry-aware RMSD, and ETKDG-style distance-geometry conformer
   generation.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_FORCEFIELD`, `Geom3d`, `Lapack`, `Optimize`, `Random` *)
signature CHEM_GEOM3D =
sig
  (* A single row of an internal-coordinate Z-matrix representation. *)
  type zmatrix_row = {
    atomicNum : int,
    bondRef : int option,
    bondLen : real,
    angleRef : int option,
    angleDeg : real,
    dihedralRef : int option,
    dihedralDeg : real
  }

  (* `bondLength (coords, i, j)` returns the Euclidean distance in Angstroms between atoms `i` and `j`.

     Raises: `ChemError.Error` with `Format` if `i` or `j` is out of bounds or coordinates are non-finite.

     Example: `Real.abs (bondLength (Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.5, 0.0, 0.0)], 0, 1) - 1.5) < 1.0e~12` *)
  val bondLength : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id -> real

  (* `bondAngle (coords, i, j, k)` returns the bond angle `i - j - k` in degrees (`[0.0, 180.0]`) using `Geom3d.angle3`.

     Raises: `ChemError.Error` with `Format` if any index is out of bounds or coordinates are non-finite.

     Example: `Real.abs (bondAngle (Vector.fromList [Geom3d.pt3 (1.0, 0.0, 0.0), Geom3d.origin3, Geom3d.pt3 (0.0, 1.0, 0.0)], 0, 1, 2) - 90.0) < 1.0e~9` *)
  val bondAngle : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id -> real

  (* `dihedralAngle (coords, i, j, k, l)` returns the signed dihedral torsion angle `i - j - k - l` in degrees (`(~180.0, 180.0]`) using `Geom3d.dihedral3`.

     Raises: `ChemError.Error` with `Format` if any index is out of bounds or coordinates are non-finite.

     Example: `Real.abs (dihedralAngle (Vector.fromList [Geom3d.pt3 (0.0, 1.0, 0.0), Geom3d.origin3, Geom3d.pt3 (0.0, 0.0, 1.0), Geom3d.pt3 (0.0, ~1.0, 1.0)], 0, 1, 2, 3) - 180.0) < 1.0e~9` *)
  val dihedralAngle : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id -> real

  (* `setDihedral (mol, coords, i, j, k, l, deg)` rotates the downstream fragment attached to `k` around bond `j -> k` so torsion `i - j - k - l` equals `deg` degrees.

     Uses `Geom3d.rodriguesRotate3` on the connected subgraph reachable from `k` without crossing bond `(j, k)`.

     Raises: `ChemError.Error` with `Format` if lengths mismatch, indices are invalid, `(j, k)` is not an acyclic bond, or `j -> k` has zero length.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] val m = ChemMol.Builder.freeze b val c = Vector.fromList [Geom3d.pt3 (0.0, 1.0, 0.0), Geom3d.origin3, Geom3d.pt3 (0.0, 0.0, 1.0), Geom3d.pt3 (0.0, ~1.0, 1.0)] val c2 = setDihedral (m, c, 0, 1, 2, 3, 60.0) in Real.abs (dihedralAngle (c2, 0, 1, 2, 3) - 60.0) < 1.0e~9 end` *)
  val setDihedral : ChemMol.t * Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * real -> Geom3d.point3 vector

  (* `toZMatrix (mol, coords)` converts Cartesian 3D coordinates of `mol` into a Z-matrix aligned with atom indices `0 .. atomCount mol - 1`.

     Raises: `ChemError.Error` with `Format` if `Vector.length coords <> ChemMol.atomCount mol` or coordinates are non-finite.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in Vector.length (toZMatrix (ChemMol.Builder.freeze b, Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.54, 0.0, 0.0)])) = 2 end` *)
  val toZMatrix : ChemMol.t * Geom3d.point3 vector -> zmatrix_row vector

  (* `fromZMatrix rows` reconstructs Cartesian 3D coordinates from Z-matrix `rows`.

     Raises: `ChemError.Error` with `Format` if any reference index is invalid (`< 0` or `>= i`), `bondLen < 0.0`, or values are non-finite.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (3, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = (ChemMol.Builder.addBond (b, mkB (0, 1)); ChemMol.Builder.addBond (b, mkB (1, 2))) val m = ChemMol.Builder.freeze b val c = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.54, 0.0, 0.0), Geom3d.pt3 (2.05, 1.45, 0.0)] in Real.abs (kabschRmsd (c, fromZMatrix (toZMatrix (m, c)))) < 1.0e~9 end` *)
  val fromZMatrix : zmatrix_row vector -> Geom3d.point3 vector

  (* `kabschRmsd (coordsA, coordsB)` returns the minimum RMSD after optimal rigid-body superposition via `Geom3d.kabschAlign`.

     Raises: `ChemError.Error` with `Format` if lengths differ or coordinates are non-finite.

     Example: `Real.abs (kabschRmsd (Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0)], Vector.fromList [Geom3d.pt3 (0.0, 2.0, 0.0), Geom3d.pt3 (0.0, 3.0, 0.0)])) < 1.0e~12` *)
  val kabschRmsd : Geom3d.point3 vector * Geom3d.point3 vector -> real

  (* `bestSymmetryRmsd {heavyOnly} (mol, coordsA, coordsB)` computes the minimum Kabsch RMSD over molecular graph automorphisms via `GraphIso.vf2AllIso`.

     Auto-sanitizes `Unsanitized` molecules and bounds enumeration with `ChemLimits.defaults`.

     Raises: `ChemError.Error` with `Format` if coordinate lengths mismatch `ChemMol.atomCount mol` or coordinates are non-finite.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val m = ChemMol.Builder.freeze b val c1 = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.5, 0.0, 0.0)] val c2 = Vector.fromList [Geom3d.pt3 (1.5, 0.0, 0.0), Geom3d.origin3] in Real.abs (bestSymmetryRmsd {heavyOnly = false} (m, c1, c2)) < 1.0e~12 end` *)
  val bestSymmetryRmsd : {heavyOnly : bool} -> ChemMol.t * Geom3d.point3 vector * Geom3d.point3 vector -> real

  (* `embedConformer opts mol` generates a 3D conformer for all atoms in `mol` using ETKDG-style distance geometry.

     Auto-sanitizes `Unsanitized` molecules, builds and triangle-smooths distance bounds, samples metric distances via `Random.gen`,
     embeds top 4 eigenmodes via `Lapack.eigh`, refines 4D bounds/chirality/planarity/torsions via `Optimize.lbfgs`, and projects to 3D.

     Raises: `ChemError.Error` with `Convergence` on inconsistent distance bounds or sanitization failures.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in Vector.length (embedConformer {seed = 0w1, enforceChirality = true, useTorsions = true} (ChemMol.Builder.freeze b)) = 2 end` *)
  val embedConformer : {seed : Word64.word, enforceChirality : bool, useTorsions : bool} -> ChemMol.t -> Geom3d.point3 vector

  (* `embedMultiple opts mol` generates up to `numConfs` diverse 3D conformers attached to `mol`.

     Enforces `numConfs <= #maxConformers limits` and prunes conformers within `pruneRmsd` via symmetry-aware Kabsch RMSD.

     Raises: `ChemError.Error` with `LimitExceeded` if `numConfs > #maxConformers limits`, or `Format` on invalid arguments.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in List.length (ChemMol.conformers (embedMultiple {numConfs = 2, seed = 0w42, pruneRmsd = NONE, limits = ChemLimits.defaults} (ChemMol.Builder.freeze b))) = 2 end` *)
  val embedMultiple : {numConfs : int, seed : Word64.word, pruneRmsd : real option, limits : ChemLimits.limits} -> ChemMol.t -> ChemMol.t

  (* `perceiveBonds lim mol` infers covalent single bonds from 3D coordinates using `Geom3dSpatial` and covalent radii.

     Raises: `ChemError.Error` if `mol` has more than 1 atom and no conformer, or if `lim` is invalid or exceeded.

     Example: `ChemMol.bondCount (perceiveBonds ChemLimits.defaults ChemMol.empty) = 0` *)
  val perceiveBonds : ChemLimits.limits -> ChemMol.t -> ChemMol.t
end
