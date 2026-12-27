(* Molecular fingerprints (`bit_vect`, `count_vect`), Morgan/ECFP/FCFP circular
   fingerprints with atom bit-info, MACCS 166 keys, RDKit path, atom-pair,
   and topological-torsion fingerprints, bitwise similarity metrics, Taylor-Butina
   clustering, and MaxMin diversity picking.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_SMARTS`, `Xxh64`, `Random` *)
signature CHEM_FINGERPRINT =
sig
  (* ---- Types ---- *)

  (* Dense packed bit-vector fingerprint backed by `Word32.word vector`. *)
  type bit_vect

  (* Sorted sparse count-vector fingerprint mapping 64-bit feature hashes to positive counts. *)
  type count_vect = (Word64.word * int) list

  (* ---- Bit-vector and count-vector operations ---- *)

  (* `emptyBitVect nBits` creates an all-zero `bit_vect` of length `nBits`.

     Raises: `ChemError.Error` with `Format` if `nBits <= 0`.

     Example: `numBits (emptyBitVect 128) = 128 andalso popcount (emptyBitVect 128) = 0` *)
  val emptyBitVect : int -> bit_vect

  (* `fromOnBits (nBits, bits)` builds a `bit_vect` of length `nBits` with each index in `bits` set to `true`.

     Raises: `ChemError.Error` with `Format` if `nBits <= 0` or any index is outside `0 .. nBits - 1`.

     Example: `onBits (fromOnBits (64, [3, 1, 3, 40])) = [1, 3, 40]` *)
  val fromOnBits : int * int list -> bit_vect

  (* `fromWord32Vector (nBits, words)` wraps a packed little-endian bit word vector of length `nBits`, masking trailing bits.

     Raises: `ChemError.Error` with `Format` if `nBits <= 0` or `Vector.length words <> (nBits + 31) div 32`.

     Example: `onBits (fromWord32Vector (32, Vector.fromList [0w5])) = [0, 2]` *)
  val fromWord32Vector : int * Word32.word vector -> bit_vect

  (* `toWord32Vector bv` returns the underlying packed `Word32.word vector` (32 bits per word, LSB-first).

     Example: `Vector.sub (toWord32Vector (fromOnBits (32, [0, 2])), 0) = 0w5` *)
  val toWord32Vector : bit_vect -> Word32.word vector

  (* `numBits bv` returns the bit length of `bv`.

     Example: `numBits (emptyBitVect 2048) = 2048` *)
  val numBits : bit_vect -> int

  (* `popcount bv` returns the number of set bits in `bv`.

     Example: `popcount (fromOnBits (128, [5, 17, 99])) = 3` *)
  val popcount : bit_vect -> int

  (* `getBit (bv, idx)` tests whether bit `idx` is set in `bv`.

     Raises: `ChemError.Error` with `Format` if `idx < 0` or `idx >= numBits bv`.

     Example: `getBit (fromOnBits (64, [10]), 10) andalso not (getBit (fromOnBits (64, [10]), 11))` *)
  val getBit : bit_vect * int -> bool

  (* `onBits bv` returns the ascending list of set bit indices in `bv`.

     Example: `onBits (fromOnBits (64, [63, 0, 32])) = [0, 32, 63]` *)
  val onBits : bit_vect -> int list

  (* `bitAnd (a, b)` computes the bitwise intersection of `a` and `b`.

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`.

     Example: `onBits (bitAnd (fromOnBits (64, [1, 2, 3]), fromOnBits (64, [2, 3, 4]))) = [2, 3]` *)
  val bitAnd : bit_vect * bit_vect -> bit_vect

  (* `bitOr (a, b)` computes the bitwise union of `a` and `b`.

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`.

     Example: `onBits (bitOr (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 4]))) = [1, 2, 4]` *)
  val bitOr : bit_vect * bit_vect -> bit_vect

  (* `bitXor (a, b)` computes the bitwise symmetric difference of `a` and `b`.

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`.

     Example: `onBits (bitXor (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 4]))) = [1, 4]` *)
  val bitXor : bit_vect * bit_vect -> bit_vect

  (* `foldCountVect nBits cv` folds sparse 64-bit count features modulo `nBits` into a `bit_vect`.

     Raises: `ChemError.Error` with `Format` if `nBits <= 0`.

     Example: `onBits (foldCountVect 64 [(0w65, 2), (0w3, 1)]) = [1, 3]` *)
  val foldCountVect : int -> count_vect -> bit_vect

  (* `countTotal cv` returns the sum of all feature counts in `cv`.

     Example: `countTotal [(0w1, 2), (0w5, 3)] = 5` *)
  val countTotal : count_vect -> int

  (* `countTanimoto (a, b)` computes the multiset Tanimoto similarity between `a` and `b`.

     Returns `1.0` when both count vectors are empty.

     Example: `Real.abs (countTanimoto ([(0w1, 2), (0w2, 1)], [(0w1, 1), (0w2, 1)]) - 2.0 / 3.0) < 1.0e~12` *)
  val countTanimoto : count_vect * count_vect -> real

  (* `countDice (a, b)` computes the multiset Dice similarity between `a` and `b`.

     Returns `0.0` when both count vectors are empty.

     Example: `Real.abs (countDice ([(0w1, 2)], [(0w1, 1), (0w2, 1)]) - 0.5) < 1.0e~12` *)
  val countDice : count_vect * count_vect -> real

  (* ---- Morgan / ECFP / FCFP circular fingerprints ---- *)

  (* `morgan cfg mol` computes a folded circular Morgan/ECFP or FCFP bit-vector fingerprint.

     Auto-sanitizes `Unsanitized` molecules. Uses `Xxh64` for deterministic hashing; `featureMode = true`
     computes FCFP pharmacophore invariants (donor, acceptor, acidic, basic, aromatic, halogen).

     Raises: `ChemError.Error` if `radius < 0`, `nBits <= 0`, or sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in popcount (morgan {radius = 2, nBits = 2048, useChirality = false, useBondTypes = true, featureMode = false} (ChemMol.Builder.freeze b)) > 0 end` *)
  val morgan : {
    radius : int,
    nBits : int,
    useChirality : bool,
    useBondTypes : bool,
    featureMode : bool
  } -> ChemMol.t -> bit_vect

  (* `morganCount cfg mol` computes the unfolded sparse `count_vect` Morgan fingerprint.

     Auto-sanitizes `Unsanitized` molecules and deduplicates symmetric bond-neighborhood environments.

     Raises: `ChemError.Error` if `radius < 0` or sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in countTotal (morganCount {radius = 2, useChirality = false, useBondTypes = true, featureMode = false} (ChemMol.Builder.freeze b)) > 0 end` *)
  val morganCount : {
    radius : int,
    useChirality : bool,
    useBondTypes : bool,
    featureMode : bool
  } -> ChemMol.t -> count_vect

  (* `morganWithBitInfo cfg mol` computes `fp` together with a mapping from set bit index to `(centerAtom, radius)` pairs.

     Auto-sanitizes `Unsanitized` molecules. `bitInfo` entries are sorted deterministically by bit index.

     Raises: `ChemError.Error` if `radius < 0`, `nBits <= 0`, or sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val r = morganWithBitInfo {radius = 1, nBits = 1024, useChirality = false, useBondTypes = true, featureMode = false} (ChemMol.Builder.freeze b) in length (#bitInfo r) = popcount (#fp r) end` *)
  val morganWithBitInfo : {
    radius : int,
    nBits : int,
    useChirality : bool,
    useBondTypes : bool,
    featureMode : bool
  } -> ChemMol.t -> {fp : bit_vect, bitInfo : (int * (int * int) list) list}

  (* ---- MACCS 166 structural keys ---- *)

  (* `maccs166 mol` computes the 167-bit (`0..166`) RDKit/MDL MACCS structural key fingerprint.

     Auto-sanitizes `Unsanitized` molecules. Bit `0` is always `false`; bits `1..166` match the 166 MACCS definitions.

     Raises: `ChemError.Error` if sanitization or SMARTS matching fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 7, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m = ChemMol.Builder.freeze b in numBits (maccs166 m) = 167 andalso getBit (maccs166 m, 161) end` *)
  val maccs166 : ChemMol.t -> bit_vect

  (* ---- RDKit Path, Atom Pair, and Topological Torsion fingerprints ---- *)

  (* `rdkitPath cfg mol` hashes all simple heavy-atom bond paths of length `minPath .. maxPath` into `nBits`.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if `minPath < 1`, `maxPath < minPath`, `nBits <= 0`, or sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in popcount (rdkitPath {minPath = 1, maxPath = 7, nBits = 2048} (ChemMol.Builder.freeze b)) > 0 end` *)
  val rdkitPath : {minPath : int, maxPath : int, nBits : int} -> ChemMol.t -> bit_vect

  (* `atomPair cfg mol` computes Carhart atom-pair descriptors for topological distances in `minLen .. maxLen`.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if `minLen < 1`, `maxLen < minLen`, `nBits <= 0`, or sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in popcount (atomPair {minLen = 1, maxLen = 30, nBits = 2048} (ChemMol.Builder.freeze b)) > 0 end` *)
  val atomPair : {minLen : int, maxLen : int, nBits : int} -> ChemMol.t -> bit_vect

  (* `topologicalTorsion cfg mol` hashes all simple 4-atom heavy-atom paths (torsion quadruples) into `nBits`.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if `nBits <= 0` or sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in popcount (topologicalTorsion {nBits = 2048} (ChemMol.Builder.freeze b)) > 0 end` *)
  val topologicalTorsion : {nBits : int} -> ChemMol.t -> bit_vect

  (* ---- Similarity, clustering, and diversity picking ---- *)

  (* `tanimoto (a, b)` computes the Tanimoto similarity `|a & b| / |a | b|` (`1.0` if both are empty).

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`.

     Example: `Real.abs (tanimoto (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 3])) - 1.0 / 3.0) < 1.0e~12` *)
  val tanimoto : bit_vect * bit_vect -> real

  (* `dice (a, b)` computes the Dice similarity `2 * |a & b| / (|a| + |b|)` (`0.0` if both are empty).

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`.

     Example: `Real.abs (dice (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 3])) - 0.5) < 1.0e~12` *)
  val dice : bit_vect * bit_vect -> real

  (* `cosine (a, b)` computes the Ochiai/cosine similarity `|a & b| / sqrt(|a| * |b|)` (`0.0` if either is empty).

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`.

     Example: `Real.abs (cosine (fromOnBits (64, [1, 2]), fromOnBits (64, [1, 2])) - 1.0) < 1.0e~12` *)
  val cosine : bit_vect * bit_vect -> real

  (* `tversky {alpha, beta} (a, b)` computes the asymmetric Tversky index `c / (c + alpha * aOnly + beta * bOnly)`.

     Returns `1.0` when both `a` and `b` are empty.

     Raises: `ChemError.Error` with `Format` if `numBits a <> numBits b`, or if `alpha` or `beta` is negative or non-finite.

     Example: `Real.abs (tversky {alpha = 1.0, beta = 1.0} (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 3])) - 1.0 / 3.0) < 1.0e~12` *)
  val tversky : {alpha : real, beta : real} -> bit_vect * bit_vect -> real

  (* `bulkTanimoto (query, targets)` computes `tanimoto (query, t)` for each `t` in `targets`.

     Raises: `ChemError.Error` with `Format` if any target differs in bit length from `query`.

     Example: `Vector.length (bulkTanimoto (emptyBitVect 64, Vector.fromList [emptyBitVect 64, emptyBitVect 64])) = 2` *)
  val bulkTanimoto : bit_vect * bit_vect vector -> real vector

  (* `butinaCluster {cutoff} fps` performs Taylor-Butina leader clustering on `fps` where neighbors satisfy `1.0 - tanimoto <= cutoff`.

     Returns clusters as lists of 0-based indices into `fps` (cluster centroid/leader first), ordered by descending cluster size.

     Raises: `ChemError.Error` with `Format` if `cutoff` is outside `[0.0, 1.0]` or bit lengths differ.

     Example: `length (butinaCluster {cutoff = 0.2} (Vector.fromList [fromOnBits (64, [1, 2, 3]), fromOnBits (64, [1, 2, 3]), fromOnBits (64, [20, 21, 22])])) = 2` *)
  val butinaCluster : {cutoff : real} -> bit_vect vector -> int list list

  (* `maxMinPick {count, seed} fps` selects up to `count` diverse fingerprint indices using Ashton/RDKit MaxMin picking.

     Uses `Random.gen` seeded by `seed` for the initial pick, then greedily maximizes minimum Tanimoto distance to already-picked items.

     Raises: `ChemError.Error` with `Format` if `count < 0` or bit lengths differ.

     Example: `length (maxMinPick {count = 2, seed = 0w1} (Vector.fromList [fromOnBits (64, [1]), fromOnBits (64, [2]), fromOnBits (64, [3])])) = 2` *)
  val maxMinPick : {count : int, seed : Word64.word} -> bit_vect vector -> int list
end
