# signature CHEM_FINGERPRINT

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_FINGERPRINT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_fingerprint\_sig.sml](../../../../lib/chem/chem_fingerprint_sig.sml) |

## Synopsis

```sml
signature CHEM_FINGERPRINT
structure ChemFingerprint :> CHEM_FINGERPRINT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemFingerprint`](../str/ChemFingerprint.md) | Molecular fingerprints, Morgan/ECFP/FCFP circular invariants, MACCS 166 keys, RDKit path/atom-pair/torsion descriptors, bitwise similarity, Taylor-Butina clustering, and MaxMin diversity picking. | [lib/chem/chem\_fingerprint.sml](../../../../lib/chem/chem_fingerprint.sml) |

Molecular fingerprints ([`bit_vect`](#type-bit_vect), [`count_vect`](#type-count_vect)), Morgan/ECFP/FCFP circular
fingerprints with atom bit-info, MACCS 166 keys, RDKit path, atom-pair,
and topological-torsion fingerprints, bitwise similarity metrics, Taylor-Butina
clustering, and MaxMin diversity picking.

## Contents

[Types](#types) &middot;
[Bit-vector and count-vector operations](#bit-vector-and-count-vector-operations) &middot;
[Morgan / ECFP / FCFP circular fingerprints](#morgan--ecfp--fcfp-circular-fingerprints) &middot;
[MACCS 166 structural keys](#maccs-166-structural-keys) &middot;
[RDKit Path, Atom Pair, and Topological Torsion fingerprints](#rdkit-path-atom-pair-and-topological-torsion-fingerprints) &middot;
[Similarity, clustering, and diversity picking](#similarity-clustering-and-diversity-picking)

## Interface

<pre>
signature CHEM_FINGERPRINT =
sig
  type <a href="#type-bit_vect">bit_vect</a>
  type <a href="#type-count_vect">count_vect</a> = (Word64.word * int) list
  val <a href="#val-emptybitvect">emptyBitVect</a> : int -&gt; bit_vect
  val <a href="#val-fromonbits">fromOnBits</a> : int * int list -&gt; bit_vect
  val <a href="#val-fromword32vector">fromWord32Vector</a> : int * Word32.word vector -&gt; bit_vect
  val <a href="#val-toword32vector">toWord32Vector</a> : bit_vect -&gt; Word32.word vector
  val <a href="#val-numbits">numBits</a> : bit_vect -&gt; int
  val <a href="#val-popcount">popcount</a> : bit_vect -&gt; int
  val <a href="#val-getbit">getBit</a> : bit_vect * int -&gt; bool
  val <a href="#val-onbits">onBits</a> : bit_vect -&gt; int list
  val <a href="#val-bitand">bitAnd</a> : bit_vect * bit_vect -&gt; bit_vect
  val <a href="#val-bitor">bitOr</a> : bit_vect * bit_vect -&gt; bit_vect
  val <a href="#val-bitxor">bitXor</a> : bit_vect * bit_vect -&gt; bit_vect
  val <a href="#val-foldcountvect">foldCountVect</a> : int -&gt; count_vect -&gt; bit_vect
  val <a href="#val-counttotal">countTotal</a> : count_vect -&gt; int
  val <a href="#val-counttanimoto">countTanimoto</a> : count_vect * count_vect -&gt; real
  val <a href="#val-countdice">countDice</a> : count_vect * count_vect -&gt; real
  val <a href="#val-morgan">morgan</a> : {
    <a href="#fld-morgan.radius">radius</a> : int,
    <a href="#fld-morgan.nbits">nBits</a> : int,
    <a href="#fld-morgan.usechirality">useChirality</a> : bool,
    <a href="#fld-morgan.usebondtypes">useBondTypes</a> : bool,
    <a href="#fld-morgan.featuremode">featureMode</a> : bool
  } -&gt; ChemMol.t -&gt; bit_vect
  val <a href="#val-morgancount">morganCount</a> : {
    <a href="#fld-morgancount.radius">radius</a> : int,
    <a href="#fld-morgancount.usechirality">useChirality</a> : bool,
    <a href="#fld-morgancount.usebondtypes">useBondTypes</a> : bool,
    <a href="#fld-morgancount.featuremode">featureMode</a> : bool
  } -&gt; ChemMol.t -&gt; count_vect
  val <a href="#val-morganwithbitinfo">morganWithBitInfo</a> : {
    <a href="#fld-morganwithbitinfo.radius">radius</a> : int,
    <a href="#fld-morganwithbitinfo.nbits">nBits</a> : int,
    <a href="#fld-morganwithbitinfo.usechirality">useChirality</a> : bool,
    <a href="#fld-morganwithbitinfo.usebondtypes">useBondTypes</a> : bool,
    <a href="#fld-morganwithbitinfo.featuremode">featureMode</a> : bool
  } -&gt; ChemMol.t -&gt; {fp : bit_vect, bitInfo : (int * (int * int) list) list}
  val <a href="#val-maccs166">maccs166</a> : ChemMol.t -&gt; bit_vect
  val <a href="#val-rdkitpath">rdkitPath</a> : {<a href="#fld-rdkitpath.minpath">minPath</a> : int, <a href="#fld-rdkitpath.maxpath">maxPath</a> : int, <a href="#fld-rdkitpath.nbits">nBits</a> : int} -&gt; ChemMol.t -&gt; bit_vect
  val <a href="#val-atompair">atomPair</a> : {<a href="#fld-atompair.minlen">minLen</a> : int, <a href="#fld-atompair.maxlen">maxLen</a> : int, <a href="#fld-atompair.nbits">nBits</a> : int} -&gt; ChemMol.t -&gt; bit_vect
  val <a href="#val-topologicaltorsion">topologicalTorsion</a> : {<a href="#fld-topologicaltorsion.nbits">nBits</a> : int} -&gt; ChemMol.t -&gt; bit_vect
  val <a href="#val-tanimoto">tanimoto</a> : bit_vect * bit_vect -&gt; real
  val <a href="#val-dice">dice</a> : bit_vect * bit_vect -&gt; real
  val <a href="#val-cosine">cosine</a> : bit_vect * bit_vect -&gt; real
  val <a href="#val-tversky">tversky</a> : {<a href="#fld-tversky.alpha">alpha</a> : real, <a href="#fld-tversky.beta">beta</a> : real} -&gt; bit_vect * bit_vect -&gt; real
  val <a href="#val-bulktanimoto">bulkTanimoto</a> : bit_vect * bit_vect vector -&gt; real vector
  val <a href="#val-butinacluster">butinaCluster</a> : {<a href="#fld-butinacluster.cutoff">cutoff</a> : real} -&gt; bit_vect vector -&gt; int list list
  val <a href="#val-maxminpick">maxMinPick</a> : {<a href="#fld-maxminpick.count">count</a> : int, <a href="#fld-maxminpick.seed">seed</a> : Word64.word} -&gt; bit_vect vector -&gt; int list
end
</pre>

## Types

### <a name="type-bit_vect"></a>`bit_vect`

```sml
type bit_vect
```

Dense packed bit-vector fingerprint backed by `Word32.word vector`.

### <a name="type-count_vect"></a>`count_vect`

```sml
type count_vect = (Word64.word * int) list
```

Sorted sparse count-vector fingerprint mapping 64-bit feature hashes to positive counts.

## Bit-vector and count-vector operations

### <a name="val-emptybitvect"></a>`emptyBitVect`

```sml
val emptyBitVect : int -> bit_vect
```

`emptyBitVect nBits` creates an all-zero [`bit_vect`](#type-bit_vect) of length `nBits`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `nBits <= 0`.

**Example** `numBits (emptyBitVect 128) = 128 andalso popcount (emptyBitVect 128) = 0`

### <a name="val-fromonbits"></a>`fromOnBits`

```sml
val fromOnBits : int * int list -> bit_vect
```

`fromOnBits (nBits, bits)` builds a [`bit_vect`](#type-bit_vect) of length `nBits` with each index in `bits` set to `true`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `nBits <= 0` or any index is outside `0 .. nBits - 1`.

**Example** `onBits (fromOnBits (64, [3, 1, 3, 40])) = [1, 3, 40]`

### <a name="val-fromword32vector"></a>`fromWord32Vector`

```sml
val fromWord32Vector : int * Word32.word vector -> bit_vect
```

`fromWord32Vector (nBits, words)` wraps a packed little-endian bit word vector of length `nBits`, masking trailing bits.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `nBits <= 0` or `Vector.length words <> (nBits + 31) div 32`.

**Example** `onBits (fromWord32Vector (32, Vector.fromList [0w5])) = [0, 2]`

### <a name="val-toword32vector"></a>`toWord32Vector`

```sml
val toWord32Vector : bit_vect -> Word32.word vector
```

`toWord32Vector bv` returns the underlying packed `Word32.word vector` (32 bits per word, LSB-first).

**Example** `Vector.sub (toWord32Vector (fromOnBits (32, [0, 2])), 0) = 0w5`

### <a name="val-numbits"></a>`numBits`

```sml
val numBits : bit_vect -> int
```

`numBits bv` returns the bit length of `bv`.

**Example** `numBits (emptyBitVect 2048) = 2048`

### <a name="val-popcount"></a>`popcount`

```sml
val popcount : bit_vect -> int
```

`popcount bv` returns the number of set bits in `bv`.

**Example** `popcount (fromOnBits (128, [5, 17, 99])) = 3`

### <a name="val-getbit"></a>`getBit`

```sml
val getBit : bit_vect * int -> bool
```

`getBit (bv, idx)` tests whether bit `idx` is set in `bv`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `idx < 0` or `idx >= numBits bv`.

**Example** `getBit (fromOnBits (64, [10]), 10) andalso not (getBit (fromOnBits (64, [10]), 11))`

### <a name="val-onbits"></a>`onBits`

```sml
val onBits : bit_vect -> int list
```

`onBits bv` returns the ascending list of set bit indices in `bv`.

**Example** `onBits (fromOnBits (64, [63, 0, 32])) = [0, 32, 63]`

### <a name="val-bitand"></a>`bitAnd`

```sml
val bitAnd : bit_vect * bit_vect -> bit_vect
```

`bitAnd (a, b)` computes the bitwise intersection of `a` and `b`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`.

**Example** `onBits (bitAnd (fromOnBits (64, [1, 2, 3]), fromOnBits (64, [2, 3, 4]))) = [2, 3]`

### <a name="val-bitor"></a>`bitOr`

```sml
val bitOr : bit_vect * bit_vect -> bit_vect
```

`bitOr (a, b)` computes the bitwise union of `a` and `b`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`.

**Example** `onBits (bitOr (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 4]))) = [1, 2, 4]`

### <a name="val-bitxor"></a>`bitXor`

```sml
val bitXor : bit_vect * bit_vect -> bit_vect
```

`bitXor (a, b)` computes the bitwise symmetric difference of `a` and `b`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`.

**Example** `onBits (bitXor (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 4]))) = [1, 4]`

### <a name="val-foldcountvect"></a>`foldCountVect`

```sml
val foldCountVect : int -> count_vect -> bit_vect
```

`foldCountVect nBits cv` folds sparse 64-bit count features modulo `nBits` into a [`bit_vect`](#type-bit_vect).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `nBits <= 0`.

**Example** `onBits (foldCountVect 64 [(0w65, 2), (0w3, 1)]) = [1, 3]`

### <a name="val-counttotal"></a>`countTotal`

```sml
val countTotal : count_vect -> int
```

`countTotal cv` returns the sum of all feature counts in `cv`.

**Example** `countTotal [(0w1, 2), (0w5, 3)] = 5`

### <a name="val-counttanimoto"></a>`countTanimoto`

```sml
val countTanimoto : count_vect * count_vect -> real
```

`countTanimoto (a, b)` computes the multiset Tanimoto similarity between `a` and `b`.

Returns `1.0` when both count vectors are empty.

**Example** `Real.abs (countTanimoto ([(0w1, 2), (0w2, 1)], [(0w1, 1), (0w2, 1)]) - 2.0 / 3.0) < 1.0e~12`

### <a name="val-countdice"></a>`countDice`

```sml
val countDice : count_vect * count_vect -> real
```

`countDice (a, b)` computes the multiset Dice similarity between `a` and `b`.

Returns `0.0` when both count vectors are empty.

**Example** `Real.abs (countDice ([(0w1, 2)], [(0w1, 1), (0w2, 1)]) - 0.5) < 1.0e~12`

## Morgan / ECFP / FCFP circular fingerprints

### <a name="val-morgan"></a>`morgan`

```sml
val morgan : {
  radius : int,
  nBits : int,
  useChirality : bool,
  useBondTypes : bool,
  featureMode : bool
} -> ChemMol.t -> bit_vect
```

`morgan cfg mol` computes a folded circular Morgan/ECFP or FCFP bit-vector fingerprint.

Auto-sanitizes `Unsanitized` molecules. Uses [`Xxh64`](../../checksum/str/Xxh64.md) for deterministic hashing; `featureMode = true`
computes FCFP pharmacophore invariants (donor, acceptor, acidic, basic, aromatic, halogen).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `radius < 0`, `nBits <= 0`, or sanitization fails.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in popcount (morgan {radius = 2, nBits = 2048, useChirality = false, useBondTypes = true, featureMode = false} (ChemMol.Builder.freeze b)) > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morgan.radius"></a>`radius` | `int` |  |
| <a name="fld-morgan.nbits"></a>`nBits` | `int` |  |
| <a name="fld-morgan.usechirality"></a>`useChirality` | `bool` |  |
| <a name="fld-morgan.usebondtypes"></a>`useBondTypes` | `bool` |  |
| <a name="fld-morgan.featuremode"></a>`featureMode` | `bool` |  |

### <a name="val-morgancount"></a>`morganCount`

```sml
val morganCount : {
  radius : int,
  useChirality : bool,
  useBondTypes : bool,
  featureMode : bool
} -> ChemMol.t -> count_vect
```

`morganCount cfg mol` computes the unfolded sparse [`count_vect`](#type-count_vect) Morgan fingerprint.

Auto-sanitizes `Unsanitized` molecules and deduplicates symmetric bond-neighborhood environments.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `radius < 0` or sanitization fails.

**Example** `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in countTotal (morganCount {radius = 2, useChirality = false, useBondTypes = true, featureMode = false} (ChemMol.Builder.freeze b)) > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morgancount.radius"></a>`radius` | `int` |  |
| <a name="fld-morgancount.usechirality"></a>`useChirality` | `bool` |  |
| <a name="fld-morgancount.usebondtypes"></a>`useBondTypes` | `bool` |  |
| <a name="fld-morgancount.featuremode"></a>`featureMode` | `bool` |  |

### <a name="val-morganwithbitinfo"></a>`morganWithBitInfo`

```sml
val morganWithBitInfo : {
  radius : int,
  nBits : int,
  useChirality : bool,
  useBondTypes : bool,
  featureMode : bool
} -> ChemMol.t -> {fp : bit_vect, bitInfo : (int * (int * int) list) list}
```

`morganWithBitInfo cfg mol` computes `fp` together with a mapping from set bit index to `(centerAtom, radius)` pairs.

Auto-sanitizes `Unsanitized` molecules. `bitInfo` entries are sorted deterministically by bit index.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `radius < 0`, `nBits <= 0`, or sanitization fails.

**Example** `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val r = morganWithBitInfo {radius = 1, nBits = 1024, useChirality = false, useBondTypes = true, featureMode = false} (ChemMol.Builder.freeze b) in length (#bitInfo r) = popcount (#fp r) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morganwithbitinfo.radius"></a>`radius` | `int` |  |
| <a name="fld-morganwithbitinfo.nbits"></a>`nBits` | `int` |  |
| <a name="fld-morganwithbitinfo.usechirality"></a>`useChirality` | `bool` |  |
| <a name="fld-morganwithbitinfo.usebondtypes"></a>`useBondTypes` | `bool` |  |
| <a name="fld-morganwithbitinfo.featuremode"></a>`featureMode` | `bool` |  |

## MACCS 166 structural keys

### <a name="val-maccs166"></a>`maccs166`

```sml
val maccs166 : ChemMol.t -> bit_vect
```

`maccs166 mol` computes the 167-bit (`0..166`) RDKit/MDL MACCS structural key fingerprint.

Auto-sanitizes `Unsanitized` molecules. Bit `0` is always `false`; bits `1..166` match the 166 MACCS definitions.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if sanitization or SMARTS matching fails.

**Example** `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 7, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m = ChemMol.Builder.freeze b in numBits (maccs166 m) = 167 andalso getBit (maccs166 m, 161) end`

## RDKit Path, Atom Pair, and Topological Torsion fingerprints

### <a name="val-rdkitpath"></a>`rdkitPath`

```sml
val rdkitPath : {minPath : int, maxPath : int, nBits : int} -> ChemMol.t -> bit_vect
```

`rdkitPath cfg mol` hashes all simple heavy-atom bond paths of length `minPath .. maxPath` into `nBits`.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `minPath < 1`, `maxPath < minPath`, `nBits <= 0`, or sanitization fails.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in popcount (rdkitPath {minPath = 1, maxPath = 7, nBits = 2048} (ChemMol.Builder.freeze b)) > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rdkitpath.minpath"></a>`minPath` | `int` |  |
| <a name="fld-rdkitpath.maxpath"></a>`maxPath` | `int` |  |
| <a name="fld-rdkitpath.nbits"></a>`nBits` | `int` |  |

### <a name="val-atompair"></a>`atomPair`

```sml
val atomPair : {minLen : int, maxLen : int, nBits : int} -> ChemMol.t -> bit_vect
```

`atomPair cfg mol` computes Carhart atom-pair descriptors for topological distances in `minLen .. maxLen`.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `minLen < 1`, `maxLen < minLen`, `nBits <= 0`, or sanitization fails.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in popcount (atomPair {minLen = 1, maxLen = 30, nBits = 2048} (ChemMol.Builder.freeze b)) > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-atompair.minlen"></a>`minLen` | `int` |  |
| <a name="fld-atompair.maxlen"></a>`maxLen` | `int` |  |
| <a name="fld-atompair.nbits"></a>`nBits` | `int` |  |

### <a name="val-topologicaltorsion"></a>`topologicalTorsion`

```sml
val topologicalTorsion : {nBits : int} -> ChemMol.t -> bit_vect
```

`topologicalTorsion cfg mol` hashes all simple 4-atom heavy-atom paths (torsion quadruples) into `nBits`.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `nBits <= 0` or sanitization fails.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in popcount (topologicalTorsion {nBits = 2048} (ChemMol.Builder.freeze b)) > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topologicaltorsion.nbits"></a>`nBits` | `int` |  |

## Similarity, clustering, and diversity picking

### <a name="val-tanimoto"></a>`tanimoto`

```sml
val tanimoto : bit_vect * bit_vect -> real
```

`tanimoto (a, b)` computes the Tanimoto similarity `|a & b| / |a | b|` (`1.0` if both are empty).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`.

**Example** `Real.abs (tanimoto (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 3])) - 1.0 / 3.0) < 1.0e~12`

### <a name="val-dice"></a>`dice`

```sml
val dice : bit_vect * bit_vect -> real
```

`dice (a, b)` computes the Dice similarity `2 * |a & b| / (|a| + |b|)` (`0.0` if both are empty).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`.

**Example** `Real.abs (dice (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 3])) - 0.5) < 1.0e~12`

### <a name="val-cosine"></a>`cosine`

```sml
val cosine : bit_vect * bit_vect -> real
```

`cosine (a, b)` computes the Ochiai/cosine similarity `|a & b| / sqrt(|a| * |b|)` (`0.0` if either is empty).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`.

**Example** `Real.abs (cosine (fromOnBits (64, [1, 2]), fromOnBits (64, [1, 2])) - 1.0) < 1.0e~12`

### <a name="val-tversky"></a>`tversky`

```sml
val tversky : {alpha : real, beta : real} -> bit_vect * bit_vect -> real
```

`tversky {alpha, beta} (a, b)` computes the asymmetric Tversky index `c / (c + alpha * aOnly + beta * bOnly)`.

Returns `1.0` when both `a` and `b` are empty.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `numBits a <> numBits b`, or if `alpha` or `beta` is negative or non-finite.

**Example** `Real.abs (tversky {alpha = 1.0, beta = 1.0} (fromOnBits (64, [1, 2]), fromOnBits (64, [2, 3])) - 1.0 / 3.0) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tversky.alpha"></a>`alpha` | `real` |  |
| <a name="fld-tversky.beta"></a>`beta` | `real` |  |

### <a name="val-bulktanimoto"></a>`bulkTanimoto`

```sml
val bulkTanimoto : bit_vect * bit_vect vector -> real vector
```

`bulkTanimoto (query, targets)` computes `tanimoto (query, t)` for each `t` in `targets`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any target differs in bit length from `query`.

**Example** `Vector.length (bulkTanimoto (emptyBitVect 64, Vector.fromList [emptyBitVect 64, emptyBitVect 64])) = 2`

### <a name="val-butinacluster"></a>`butinaCluster`

```sml
val butinaCluster : {cutoff : real} -> bit_vect vector -> int list list
```

`butinaCluster {cutoff} fps` performs Taylor-Butina leader clustering on `fps` where neighbors satisfy `1.0 - tanimoto <= cutoff`.

Returns clusters as lists of 0-based indices into `fps` (cluster centroid/leader first), ordered by descending cluster size.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `cutoff` is outside `[0.0, 1.0]` or bit lengths differ.

**Example** `length (butinaCluster {cutoff = 0.2} (Vector.fromList [fromOnBits (64, [1, 2, 3]), fromOnBits (64, [1, 2, 3]), fromOnBits (64, [20, 21, 22])])) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-butinacluster.cutoff"></a>`cutoff` | `real` |  |

### <a name="val-maxminpick"></a>`maxMinPick`

```sml
val maxMinPick : {count : int, seed : Word64.word} -> bit_vect vector -> int list
```

`maxMinPick {count, seed} fps` selects up to `count` diverse fingerprint indices using Ashton/RDKit MaxMin picking.

Uses [`Random.gen`](../../random/sig/RANDOM.md#type-gen) seeded by `seed` for the initial pick, then greedily maximizes minimum Tanimoto distance to already-picked items.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `count < 0` or bit lengths differ.

**Example** `length (maxMinPick {count = 2, seed = 0w1} (Vector.fromList [fromOnBits (64, [1]), fromOnBits (64, [2]), fromOnBits (64, [3])])) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxminpick.count"></a>`count` | `int` |  |
| <a name="fld-maxminpick.seed"></a>`seed` | `Word64.word` |  |

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), [`CHEM_SMARTS`](../sig/CHEM_SMARTS.md), `Xxh64`, `Random`

---

<sub>Generated by runedoc from lib/chem/chem\_fingerprint\_sig.sml; do not edit.</sub>
