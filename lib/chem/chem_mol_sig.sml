(* Immutable densely-indexed molecular graph (`ChemMol.t`), mutable/functional
   `Builder`, conformers, enhanced stereo groups, implicit/explicit hydrogen
   manipulation, and bidirectional `lib/graph` bridges.

   For tetrahedral centers (`TetraCW` / `TetraCCW`), parity is defined over the
   atom's neighbors in `bond_id` order `[n0, n1, n2, n3]`, with a single implicit
   or unindexed `explicitH` hydrogen (or lone pair) treated as the final fourth
   ligand `[n0, n1, n2, H]`.

   Area: Science and engineering

   See also: `CHEM_ELEMENT`, `CHEM_PERCEIVE`, `GraphCsr`, `Graph` *)
signature CHEM_MOL =
sig
  (* Dense 0-based atom index in `0 .. atomCount mol - 1`. *)
  type atom_id = int

  (* Dense 0-based bond index in `0 .. bondCount mol - 1`. *)
  type bond_id = int

  (* Atomic orbital hybridization perceived or assigned on an atom. *)
  datatype hybridization =
      S               (* s-orbital (terminal H, He). *)
    | Sp              (* Linear sp hybridization. *)
    | Sp2             (* Trigonal planar sp2 hybridization. *)
    | Sp3             (* Tetrahedral sp3 hybridization. *)
    | Sp3d            (* Trigonal bipyramidal sp3d hybridization. *)
    | Sp3d2           (* Octahedral sp3d2 hybridization. *)
    | HybUnspecified  (* Unspecified or unperceived hybridization. *)

  (* IUPAC 2013 Cahn-Ingold-Prelog stereodescriptor for chiral centers and double bonds. *)
  datatype cip_label =
      CipR       (* Tetrahedral (R) configuration. *)
    | CipS       (* Tetrahedral (S) configuration. *)
    | CipLowerR  (* Pseudoasymmetric (r) configuration. *)
    | CipLowerS  (* Pseudoasymmetric (s) configuration. *)
    | CipE       (* Alkene/double-bond entgegen (E) configuration. *)
    | CipZ       (* Alkene/double-bond zusammen (Z) configuration. *)

  (* Local stereochemical parity at an atom. *)
  datatype atom_stereo =
      AtomStereoNone             (* No local atom stereochemistry. *)
    | TetraCW                    (* Clockwise tetrahedral ligand order looking from first neighbor. *)
    | TetraCCW                   (* Counter-clockwise tetrahedral ligand order looking from first neighbor. *)
    | Allene of int              (* Extended tetrahedral allene-like parity `1..2`. *)
    | SquarePlanar of int        (* Square-planar stereochemical arrangement `1..3`. *)
    | TrigonalBipyramidal of int (* Trigonal bipyramidal stereochemical arrangement `1..20`. *)
    | Octahedral of int          (* Octahedral stereochemical arrangement `1..30`. *)

  (* Chemical bond order classification. *)
  datatype bond_order =
      Single     (* Single covalent bond (order 1). *)
    | Double     (* Double covalent bond (order 2). *)
    | Triple     (* Triple covalent bond (order 3). *)
    | Quadruple  (* Quadruple metal-metal or specialty bond (order 4). *)
    | Aromatic   (* Delocalized aromatic bond. *)
    | Dative     (* Coordinate / dative bond from `src` donor to `dst` acceptor. *)
    | Hydrogen   (* Explicit hydrogen bond. *)
    | BondAny    (* Wildcard / unspecified bond order. *)

  (* Double-bond stereochemical configuration. *)
  datatype bond_stereo =
      BondStereoNone  (* Unspecified or non-stereogenic double-bond geometry. *)
    | StereoE         (* Opposite-side (E) configuration wrt CIP priorities. *)
    | StereoZ         (* Same-side (Z) configuration wrt CIP priorities. *)
    | StereoCis       (* Cis configuration wrt `stereoAtoms`. *)
    | StereoTrans     (* Trans configuration wrt `stereoAtoms`. *)
    | StereoEither    (* Crossed / explicitly unspecified double-bond stereochemistry. *)

  (* 2D wedge/hash or SMILES cis/trans directional bond annotation. *)
  datatype bond_dir =
      DirNone   (* No directional bond annotation. *)
    | DirWedge  (* Solid wedge pointing up toward viewer from `src` to `dst`. *)
    | DirHash   (* Hashed wedge pointing away from viewer from `src` to `dst`. *)
    | DirWavy   (* Wavy bond indicating unknown/racemic stereochemistry. *)
    | DirUp     (* OpenSMILES `/` upward bond direction. *)
    | DirDown   (* OpenSMILES `\` downward bond direction. *)

  (* Enhanced V3000 / CXSMILES stereocenter group kind. *)
  datatype stereo_group_kind =
      StereoAbs         (* Absolute known enantiomer configuration. *)
    | StereoAnd of int  (* Racemic/enantiomeric mixture (`ANDn`). *)
    | StereoOr of int   (* Relative unknown single enantiomer (`ORn`). *)

  (* Collection of stereocenters sharing an enhanced stereochemical group. *)
  type stereo_group = {
    kind : stereo_group_kind,
    atoms : atom_id list
  }

  (* Immutable per-atom chemical and stereochemical attributes. *)
  type atom = {
    atomicNum : int,
    formalCharge : int,
    isotope : int option,
    explicitH : int,
    implicitH : int,
    radicals : int,
    aromatic : bool,
    hybridization : hybridization,
    stereo : atom_stereo,
    cip : cip_label option,
    atomMap : int option,
    props : (string * string) list
  }

  (* Immutable per-bond chemical and stereochemical attributes. *)
  type bond = {
    src : atom_id,
    dst : atom_id,
    order : bond_order,
    aromatic : bool,
    conjugated : bool,
    stereo : bond_stereo,
    cip : cip_label option,
    dir : bond_dir,
    stereoAtoms : (atom_id * atom_id) option
  }

  (* A 2D (`is3d = false`) or 3D (`is3d = true`) coordinate conformer aligned with `0 .. atomCount mol - 1`. *)
  type conformer = {
    id : int,
    is3d : bool,
    coords : Geom3d.point3 vector
  }

  (* Aromaticity perception model selector. *)
  datatype aromaticity_model =
      AromaticityRdkit       (* RDKit Hueckel model over simple rings and fused perimeters. *)
    | AromaticityOpenSmiles  (* OpenSMILES aromatic element and 4n+2 Hueckel model. *)
    | AromaticityMdl         (* MDL 6-membered conjugated C/N aromaticity model. *)

  (* Molecular perception and sanitization status. *)
  datatype sanitize_state =
      Unsanitized                    (* Raw parsed or constructed molecule before perception. *)
    | Sanitized of aromaticity_model (* Validated and perceived under the given aromaticity model. *)

  (* Perceived ring systems: SSSR (minimal cycle basis), Vismara relevant cycles, and membership masks. *)
  type ring_info = {
    sssr : {atoms : atom_id list, bonds : bond_id list} list,
    relevantCycles : {atoms : atom_id list, bonds : bond_id list} list,
    atomRingMembership : bool vector,
    bondRingMembership : bool vector
  }

  (* Immutable densely-indexed molecular graph. *)
  type t

  (* The empty molecule with zero atoms and zero bonds.

     Example: `atomCount empty = 0 andalso bondCount empty = 0` *)
  val empty : t

  (* `atomCount m` returns the number of explicit atom vertices in `m`.

     Example: `atomCount empty = 0` *)
  val atomCount : t -> int

  (* `bondCount m` returns the number of covalent/explicit bonds in `m`.

     Example: `bondCount empty = 0` *)
  val bondCount : t -> int

  (* `atom (m, a)` returns the `atom` record at index `a`.

     Raises: `ChemError.Error` with `Format` if `a < 0` or `a >= atomCount m`. *)
  val atom : t * atom_id -> atom

  (* `bond (m, b)` returns the `bond` record at index `b`.

     Raises: `ChemError.Error` with `Format` if `b < 0` or `b >= bondCount m`. *)
  val bond : t * bond_id -> bond

  (* `bondBetween (m, a1, a2)` returns `SOME b` if an edge connects `a1` and `a2`, or `NONE`. *)
  val bondBetween : t * atom_id * atom_id -> bond_id option

  (* `neighbors (m, a)` returns `(neighborAtomId, bondId)` pairs incident to `a` in ascending `bondId` order.

     Raises: `ChemError.Error` with `Format` if `a` is out of range. *)
  val neighbors : t * atom_id -> (atom_id * bond_id) list

  (* `degree (m, a)` returns the number of explicit incident bonds at `a`.

     Raises: `ChemError.Error` with `Format` if `a` is out of range. *)
  val degree : t * atom_id -> int

  (* `totalHydrogens (m, a)` returns the sum of `explicitH`, `implicitH`, and explicit hydrogen neighbors of `a`.

     Raises: `ChemError.Error` with `Format` if `a` is out of range. *)
  val totalHydrogens : t * atom_id -> int

  (* `totalValence (m, a)` returns the total valence of `a` including explicit bonds, `explicitH`, and `implicitH`.

     Raises: `ChemError.Error` with `Format` if `a` is out of range. *)
  val totalValence : t * atom_id -> int

  (* `sanitizeState m` returns whether `m` is `Unsanitized` or `Sanitized` and under which model.

     Example: `sanitizeState empty = Unsanitized` *)
  val sanitizeState : t -> sanitize_state

  (* `ringInfo m` returns `SOME info` if ring perception has been populated on `m`, or `NONE`.

     Example: `not (Option.isSome (ringInfo empty))` *)
  val ringInfo : t -> ring_info option

  (* `conformers m` returns all stored 2D/3D coordinate conformers of `m`.

     Example: `List.null (conformers empty)` *)
  val conformers : t -> conformer list

  (* `withConformer (m, conf)` returns `m` with `conf` added or replacing any conformer sharing `#id conf`.

     Raises: `ChemError.Error` with `Format` if `Vector.length (#coords conf) <> atomCount m`. *)
  val withConformer : t * conformer -> t

  (* `stereoGroups m` returns all enhanced `ABS`/`AND`/`OR` stereocenter groups of `m`. *)
  val stereoGroups : t -> stereo_group list

  (* `props m` returns molecule-level key-value metadata properties. *)
  val props : t -> (string * string) list

  (* `getProp (m, key)` returns `SOME value` if `key` is set on `m`, or `NONE`. *)
  val getProp : t * string -> string option

  (* `setProp (m, key, value)` returns `m` with molecule property `key` bound to `value`.

     Example: `getProp (setProp (empty, "name", "water"), "name") = SOME "water"` *)
  val setProp : t * string * string -> t

  (* `title m` returns the title string of `m` (`""` if unset).

     Example: `title empty = ""` *)
  val title : t -> string

  (* `withTitle (m, t)` returns `m` with its title set to `t`.

     Example: `title (withTitle (empty, "benzene")) = "benzene"` *)
  val withTitle : t * string -> t

  (* `addHydrogens {explicitOnly, addCoords} m` materializes implicit and/or unindexed `explicitH` hydrogens as explicit vertices.

     When `addCoords` is `true`, approximate 2D or 3D positions are generated for newly added hydrogens in existing conformers. *)
  val addHydrogens : {explicitOnly : bool, addCoords : bool} -> t -> t

  (* `removeHydrogens {keepChiral, keepIsotopes, keepMapped} m` folds removable explicit degree-1 hydrogens back into heavy-atom hydrogen counts.

     Preserves chiral-attached, isotopically labeled, or atom-mapped hydrogens according to the flags, and adjusts tetrahedral parity when removing an explicit chiral hydrogen. *)
  val removeHydrogens : {keepChiral : bool, keepIsotopes : bool, keepMapped : bool} -> t -> t

  (* `splitFragments m` decomposes `m` into its connected molecular components ordered by smallest original `atom_id`.

     Example: `List.null (splitFragments empty)` *)
  val splitFragments : t -> t list

  (* `combine (m1, m2)` returns the disjoint union of `m1` and `m2` with shifted indices.

     Example: `atomCount (combine (empty, empty)) = 0` *)
  val combine : t * t -> t

  (* `toGraphCsr m` converts `m`'s bond topology into an undirected unweighted `GraphCsr.t` preserving atom and bond indices.

     Example: `GraphCsr.nodeCount (toGraphCsr empty) = 0` *)
  val toGraphCsr : t -> GraphCsr.t

  (* `toGraph m` converts `m` into an undirected `(atom, bond) Graph.t`.

     Example: `Graph.nodeCount (toGraph empty) = 0` *)
  val toGraph : t -> (atom, bond) Graph.t

  (* `fromGraph g` constructs a densely-indexed `Unsanitized` `ChemMol.t` from an `(atom, bond) Graph.t`.

     Raises: `ChemError.Error` on invalid atomic numbers, self-loops, or parallel edges.

     Example: `atomCount (fromGraph (toGraph empty)) = 0` *)
  val fromGraph : (atom, bond) Graph.t -> t

  (* Imperative/incremental builder for constructing or updating `ChemMol.t` values. *)
  structure Builder :
  sig
    (* Mutable molecular graph builder. *)
    type builder

    (* `new ()` creates an empty `Builder.builder`. *)
    val new : unit -> builder

    (* `fromMol m` initializes a mutable builder pre-populated with all data from `m`. *)
    val fromMol : t -> builder

    (* `addAtom (b, at)` appends atom `at` and returns its dense `atom_id`.

       Raises: `ChemError.Error` with `Valence` if `#atomicNum at` is outside `0 .. 118`. *)
    val addAtom : builder * atom -> atom_id

    (* `addBond (b, bd)` appends bond `bd` and returns its dense `bond_id`.

       Raises: `ChemError.Error` with `Format` on out-of-range endpoints, self-loops, or duplicate bonds. *)
    val addBond : builder * bond -> bond_id

    (* `setAtom (b, id, at)` replaces the atom record at `id`.

       Raises: `ChemError.Error` on out-of-range `id` or invalid `#atomicNum at`. *)
    val setAtom : builder * atom_id * atom -> unit

    (* `setBond (b, id, bd)` replaces the bond record at `id`.

       Raises: `ChemError.Error` on out-of-range `id` or invalid endpoints. *)
    val setBond : builder * bond_id * bond -> unit

    (* `setConformer (b, conf)` adds `conf` or replaces any existing conformer with matching `#id conf`. *)
    val setConformer : builder * conformer -> unit

    (* `addStereoGroup (b, sg)` appends enhanced stereo group `sg` to the builder. *)
    val addStereoGroup : builder * stereo_group -> unit

    (* `setProp (b, key, value)` sets molecule-level property `key` to `value`. *)
    val setProp : builder * string * string -> unit

    (* `setTitle (b, s)` sets the molecule title to `s`. *)
    val setTitle : builder * string -> unit

    (* `setSanitizeState (b, st)` sets the molecule's `sanitize_state` to `st`. *)
    val setSanitizeState : builder * sanitize_state -> unit

    (* `setRingInfo (b, ri)` sets the molecule's cached `ring_info` to `ri`. *)
    val setRingInfo : builder * ring_info option -> unit

    (* `freeze b` validates conformer lengths and returns an immutable `ChemMol.t`.

       Raises: `ChemError.Error` with `Format` if any conformer's coordinate vector length mismatches `atomCount`. *)
    val freeze : builder -> t
  end
end
