(* Immutable densely-indexed molecular graph and `Builder` implementation.

   Implements: CHEM_MOL *)
structure ChemMol :> CHEM_MOL =
struct
  type atom_id = int
  type bond_id = int

  datatype hybridization =
      S
    | Sp
    | Sp2
    | Sp3
    | Sp3d
    | Sp3d2
    | HybUnspecified

  datatype cip_label =
      CipR
    | CipS
    | CipLowerR
    | CipLowerS
    | CipE
    | CipZ

  datatype atom_stereo =
      AtomStereoNone
    | TetraCW
    | TetraCCW
    | Allene of int
    | SquarePlanar of int
    | TrigonalBipyramidal of int
    | Octahedral of int

  datatype bond_order =
      Single
    | Double
    | Triple
    | Quadruple
    | Aromatic
    | Dative
    | Hydrogen
    | BondAny

  datatype bond_stereo =
      BondStereoNone
    | StereoE
    | StereoZ
    | StereoCis
    | StereoTrans
    | StereoEither

  datatype bond_dir =
      DirNone
    | DirWedge
    | DirHash
    | DirWavy
    | DirUp
    | DirDown

  datatype stereo_group_kind =
      StereoAbs
    | StereoAnd of int
    | StereoOr of int

  type stereo_group = {
    kind : stereo_group_kind,
    atoms : atom_id list
  }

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

  type conformer = {
    id : int,
    is3d : bool,
    coords : Geom3d.point3 vector
  }

  datatype aromaticity_model =
      AromaticityRdkit
    | AromaticityOpenSmiles
    | AromaticityMdl

  datatype sanitize_state =
      Unsanitized
    | Sanitized of aromaticity_model

  type ring_info = {
    sssr : {atoms : atom_id list, bonds : bond_id list} list,
    relevantCycles : {atoms : atom_id list, bonds : bond_id list} list,
    atomRingMembership : bool vector,
    bondRingMembership : bool vector
  }

  type t = {
    atoms : atom vector,
    bonds : bond vector,
    adj : (atom_id * bond_id) list vector,
    sanitizeState : sanitize_state,
    ringInfo : ring_info option,
    conformers : conformer list,
    stereoGroups : stereo_group list,
    props : (string * string) list,
    title : string
  }

  val dummyAtom : atom = {
    atomicNum = 0,
    formalCharge = 0,
    isotope = NONE,
    explicitH = 0,
    implicitH = 0,
    radicals = 0,
    aromatic = false,
    hybridization = HybUnspecified,
    stereo = AtomStereoNone,
    cip = NONE,
    atomMap = NONE,
    props = []
  }

  val dummyBond : bond = {
    src = 0,
    dst = 0,
    order = Single,
    aromatic = false,
    conjugated = false,
    stereo = BondStereoNone,
    cip = NONE,
    dir = DirNone,
    stereoAtoms = NONE
  }

  fun validateAtomicNum (z : int) : unit =
    if z >= 0 andalso z <= ChemElement.maxAtomicNum then ()
    else ChemError.fail (ChemError.Valence, "MOL-ATOMNUM",
      "invalid atomic number " ^ Int.toString z)

  fun buildAdjacency (n : int, bonds : bond vector) : (atom_id * bond_id) list vector =
    let
      val arr = Array.array (n, [])
      val m = Vector.length bonds
      fun addRev b =
        if b < 0 then ()
        else
          let
            val bd = Vector.sub (bonds, b)
            val u = #src bd
            val v = #dst bd
          in
            Array.update (arr, u, (v, b) :: Array.sub (arr, u));
            Array.update (arr, v, (u, b) :: Array.sub (arr, v));
            addRev (b - 1)
          end
      val () = addRev (m - 1)
    in
      Array.vector arr
    end

  fun upsertConformer (confs : conformer list, c : conformer) : conformer list =
    let
      fun loop [] = [c]
        | loop (x :: xs) =
            if #id x = #id c then c :: xs
            else x :: loop xs
    in
      loop confs
    end

  fun upsertProp (ps : (string * string) list, k : string, v : string) : (string * string) list =
    let
      fun loop [] = [(k, v)]
        | loop ((pk, pv) :: rest) =
            if pk = k then (k, v) :: rest
            else (pk, pv) :: loop rest
    in
      loop ps
    end

  val empty : t = {
    atoms = Vector.fromList [],
    bonds = Vector.fromList [],
    adj = Vector.fromList [],
    sanitizeState = Unsanitized,
    ringInfo = NONE,
    conformers = [],
    stereoGroups = [],
    props = [],
    title = ""
  }

  fun atomCount (m : t) : int = Vector.length (#atoms m)
  fun bondCount (m : t) : int = Vector.length (#bonds m)

  fun atom (m : t, a : atom_id) : atom =
    if a >= 0 andalso a < atomCount m then Vector.sub (#atoms m, a)
    else ChemError.fail (ChemError.Format, "MOL-ATOM-RANGE",
      "atom id " ^ Int.toString a ^ " out of range")

  fun bond (m : t, b : bond_id) : bond =
    if b >= 0 andalso b < bondCount m then Vector.sub (#bonds m, b)
    else ChemError.fail (ChemError.Format, "MOL-BOND-RANGE",
      "bond id " ^ Int.toString b ^ " out of range")

  fun neighbors (m : t, a : atom_id) : (atom_id * bond_id) list =
    if a >= 0 andalso a < atomCount m then Vector.sub (#adj m, a)
    else ChemError.fail (ChemError.Format, "MOL-ATOM-RANGE",
      "atom id " ^ Int.toString a ^ " out of range")

  fun degree (m : t, a : atom_id) : int = List.length (neighbors (m, a))

  fun bondBetween (m : t, a1 : atom_id, a2 : atom_id) : bond_id option =
    let
      val n = atomCount m
    in
      if a1 < 0 orelse a1 >= n orelse a2 < 0 orelse a2 >= n then NONE
      else
        case List.find (fn (nbr, _) => nbr = a2) (Vector.sub (#adj m, a1)) of
          SOME (_, b) => SOME b
        | NONE => NONE
    end

  fun totalHydrogens (m : t, a : atom_id) : int =
    let
      val at = atom (m, a)
      val expHNeighbors =
        List.foldl (fn ((nbr, _), acc) =>
          if #atomicNum (Vector.sub (#atoms m, nbr)) = 1 then acc + 1 else acc)
          0 (Vector.sub (#adj m, a))
    in
      #explicitH at + #implicitH at + expHNeighbors
    end

  fun totalValence (m : t, a : atom_id) : int =
    let
      val at = atom (m, a)
      val nbrs = neighbors (m, a)
      fun countBonds ([], nonAromSum, aromCount, hasExoMultiple) =
            (nonAromSum, aromCount, hasExoMultiple)
        | countBonds ((_, bId) :: rest, nonAromSum, aromCount, hasExoMultiple) =
            let val bd = Vector.sub (#bonds m, bId)
            in
              case #order bd of
                Single => countBonds (rest, nonAromSum + 1, aromCount, hasExoMultiple)
              | Double => countBonds (rest, nonAromSum + 2, aromCount, true)
              | Triple => countBonds (rest, nonAromSum + 3, aromCount, true)
              | Quadruple => countBonds (rest, nonAromSum + 4, aromCount, true)
              | Aromatic => countBonds (rest, nonAromSum, aromCount + 1, hasExoMultiple)
              | Dative => countBonds (rest, nonAromSum + 1, aromCount, hasExoMultiple)
              | Hydrogen => countBonds (rest, nonAromSum, aromCount, hasExoMultiple)
              | BondAny => countBonds (rest, nonAromSum + 1, aromCount, hasExoMultiple)
            end
      val (nonAromSum, aromCount, hasExoMultiple) = countBonds (nbrs, 0, 0, false)
      val hSum = #explicitH at + #implicitH at
      val aromValence =
        if aromCount = 0 then 0
        else if hasExoMultiple then aromCount
        else
          let
            val z = #atomicNum at
            val q = #formalCharge at
          in
            if (z = 8 orelse z = 16 orelse z = 34 orelse z = 52) andalso q = 0 then aromCount
            else if (z = 7 orelse z = 15 orelse z = 33) andalso q = 0
                    andalso (hSum > 0 orelse nonAromSum > 0 orelse aromCount >= 3) then aromCount
            else if (z = 7 orelse z = 15 orelse z = 33) andalso q < 0 then aromCount
            else if (z = 6 orelse z = 14) andalso q <> 0 then aromCount
            else if z = 5 andalso q = 0 then aromCount
            else aromCount + 1
          end
    in
      nonAromSum + aromValence + hSum
    end

  fun sanitizeState (m : t) : sanitize_state = #sanitizeState m
  fun ringInfo (m : t) : ring_info option = #ringInfo m
  fun conformers (m : t) : conformer list = #conformers m

  fun withConformer (m : t, c : conformer) : t =
    if Vector.length (#coords c) <> atomCount m then
      ChemError.fail (ChemError.Format, "MOL-CONF-LEN",
        "conformer coordinate count does not match atom count")
    else
      {
        atoms = #atoms m,
        bonds = #bonds m,
        adj = #adj m,
        sanitizeState = #sanitizeState m,
        ringInfo = #ringInfo m,
        conformers = upsertConformer (#conformers m, c),
        stereoGroups = #stereoGroups m,
        props = #props m,
        title = #title m
      }

  fun stereoGroups (m : t) : stereo_group list = #stereoGroups m
  fun props (m : t) : (string * string) list = #props m

  fun getProp (m : t, k : string) : string option =
    Option.map #2 (List.find (fn (pk, _) => pk = k) (#props m))

  fun setProp (m : t, k : string, v : string) : t =
    {
      atoms = #atoms m,
      bonds = #bonds m,
      adj = #adj m,
      sanitizeState = #sanitizeState m,
      ringInfo = #ringInfo m,
      conformers = #conformers m,
      stereoGroups = #stereoGroups m,
      props = upsertProp (#props m, k, v),
      title = #title m
    }

  fun title (m : t) : string = #title m

  fun withTitle (m : t, s : string) : t =
    {
      atoms = #atoms m,
      bonds = #bonds m,
      adj = #adj m,
      sanitizeState = #sanitizeState m,
      ringInfo = #ringInfo m,
      conformers = #conformers m,
      stereoGroups = #stereoGroups m,
      props = #props m,
      title = s
    }

  structure Builder =
  struct
    type builder = {
      atoms : atom DynArray.t,
      bonds : bond DynArray.t,
      adjPairs : IntSet.set DynArray.t,
      conformers : conformer list ref,
      stereoGroupsRev : stereo_group list ref,
      props : (string * string) list ref,
      title : string ref,
      sanitizeState : sanitize_state ref,
      ringInfo : ring_info option ref
    }

    fun new () : builder = {
      atoms = DynArray.new (16, dummyAtom),
      bonds = DynArray.new (16, dummyBond),
      adjPairs = DynArray.new (16, IntSet.empty),
      conformers = ref [],
      stereoGroupsRev = ref [],
      props = ref [],
      title = ref "",
      sanitizeState = ref Unsanitized,
      ringInfo = ref NONE
    }

    fun fromMol (m : t) : builder =
      let
        val n = atomCount m
        val b = {
          atoms = DynArray.fromVector (#atoms m),
          bonds = DynArray.fromVector (#bonds m),
          adjPairs = DynArray.fromVector (Vector.tabulate (n, fn u =>
            List.foldl (fn ((nbr, _), s) => IntSet.add (s, nbr))
              IntSet.empty (Vector.sub (#adj m, u)))),
          conformers = ref (#conformers m),
          stereoGroupsRev = ref (List.rev (#stereoGroups m)),
          props = ref (#props m),
          title = ref (#title m),
          sanitizeState = ref (#sanitizeState m),
          ringInfo = ref (#ringInfo m)
        }
      in
        b
      end

    fun addAtom (b : builder, at : atom) : atom_id =
      let
        val () = validateAtomicNum (#atomicNum at)
        val id = DynArray.length (#atoms b)
      in
        DynArray.push (#atoms b, at);
        DynArray.push (#adjPairs b, IntSet.empty);
        id
      end

    fun addBond (b : builder, bd : bond) : bond_id =
      let
        val n = DynArray.length (#atoms b)
        val u = #src bd
        val v = #dst bd
      in
        if u < 0 orelse u >= n orelse v < 0 orelse v >= n then
          ChemError.fail (ChemError.Format, "MOL-BOND-END",
            "bond endpoint out of range")
        else if u = v then
          ChemError.fail (ChemError.Format, "MOL-SELF-LOOP",
            "self-loop bond on atom " ^ Int.toString u)
        else if IntSet.member (DynArray.sub (#adjPairs b, u), v) then
          ChemError.fail (ChemError.Format, "MOL-DUP-BOND",
            "parallel bond already exists between " ^ Int.toString u ^ " and " ^ Int.toString v)
        else
          let
            val id = DynArray.length (#bonds b)
          in
            DynArray.push (#bonds b, bd);
            DynArray.update (#adjPairs b, u, IntSet.add (DynArray.sub (#adjPairs b, u), v));
            DynArray.update (#adjPairs b, v, IntSet.add (DynArray.sub (#adjPairs b, v), u));
            id
          end
      end

    fun setAtom (b : builder, id : atom_id, at : atom) : unit =
      let
        val () = validateAtomicNum (#atomicNum at)
        val n = DynArray.length (#atoms b)
      in
        if id >= 0 andalso id < n then DynArray.update (#atoms b, id, at)
        else ChemError.fail (ChemError.Format, "MOL-ATOM-RANGE",
          "atom id " ^ Int.toString id ^ " out of range")
      end

    fun setBond (b : builder, id : bond_id, bd : bond) : unit =
      let
        val m = DynArray.length (#bonds b)
        val n = DynArray.length (#atoms b)
        val u = #src bd
        val v = #dst bd
      in
        if id < 0 orelse id >= m then
          ChemError.fail (ChemError.Format, "MOL-BOND-RANGE",
            "bond id " ^ Int.toString id ^ " out of range")
        else if u < 0 orelse u >= n orelse v < 0 orelse v >= n orelse u = v then
          ChemError.fail (ChemError.Format, "MOL-BOND-END",
            "invalid bond endpoints")
        else
          let
            val old = DynArray.sub (#bonds b, id)
          in
            if (#src old = u andalso #dst old = v) orelse (#src old = v andalso #dst old = u) then
              DynArray.update (#bonds b, id, bd)
            else
              ChemError.fail (ChemError.Format, "MOL-BOND-REWIRE",
                "setBond cannot change bond endpoints")
          end
      end

    fun setConformer (b : builder, c : conformer) : unit =
      #conformers b := upsertConformer (!(#conformers b), c)

    fun addStereoGroup (b : builder, sg : stereo_group) : unit =
      #stereoGroupsRev b := sg :: !(#stereoGroupsRev b)

    fun setProp (b : builder, k : string, v : string) : unit =
      #props b := upsertProp (!(#props b), k, v)

    fun setTitle (b : builder, s : string) : unit =
      #title b := s

    fun setSanitizeState (b : builder, st : sanitize_state) : unit =
      #sanitizeState b := st

    fun setRingInfo (b : builder, ri : ring_info option) : unit =
      #ringInfo b := ri

    fun freeze (b : builder) : t =
      let
        val atomsVec = DynArray.toVector (#atoms b)
        val bondsVec = DynArray.toVector (#bonds b)
        val n = Vector.length atomsVec
        val () =
          List.app (fn c =>
            if Vector.length (#coords c) <> n then
              ChemError.fail (ChemError.Format, "MOL-CONF-LEN",
                "conformer " ^ Int.toString (#id c) ^ " coordinate length mismatch")
            else ()) (!(#conformers b))
      in
        {
          atoms = atomsVec,
          bonds = bondsVec,
          adj = buildAdjacency (n, bondsVec),
          sanitizeState = !(#sanitizeState b),
          ringInfo = !(#ringInfo b),
          conformers = !(#conformers b),
          stereoGroups = List.rev (!(#stereoGroupsRev b)),
          props = !(#props b),
          title = !(#title b)
        }
      end
  end

  fun orthoBasis (v : Geom3d.vec3) : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3 =
    if Geom3d.norm3 v < 1.0e~9 then
      (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ)
    else
      let
        val u = Geom3d.normalize3 v
        val cand =
          if Real.abs (#dx u) < 0.8 then Geom3d.unitX
          else Geom3d.unitY
        val w1 = Geom3d.normalize3 (Geom3d.cross3 (u, cand))
        val w2 = Geom3d.normalize3 (Geom3d.cross3 (u, w1))
      in
        (u, w1, w2)
      end

  fun placeHPositions (is3d : bool, parentPos : Geom3d.point3, nbrDirs : Geom3d.vec3 list,
                       bondLen : real, count : int) : Geom3d.point3 list =
    let
      fun ptFromDir d =
        let
          val u = if Geom3d.norm3 d < 1.0e~9 then Geom3d.unitX else Geom3d.normalize3 d
        in
          Geom3d.add3 (parentPos, Geom3d.scale3 (bondLen, u))
        end
      val dirs =
        if not is3d then
          let
            val baseAngle =
              case nbrDirs of
                [] => 0.0
              | d :: _ =>
                  let val sumD = List.foldl Geom3d.addVec3 Geom3d.zeroVec3 nbrDirs
                  in Math.atan2 (~(#dy sumD), ~(#dx sumD))
                  end
            val spread = 2.0 * Math.pi / Real.fromInt (Int.max (3, count + List.length nbrDirs))
          in
            List.tabulate (count, fn k =>
              let val ang = baseAngle + (Real.fromInt k - 0.5 * Real.fromInt (count - 1)) * spread
              in Geom3d.vec3 (Math.cos ang, Math.sin ang, 0.0)
              end)
          end
        else
          case (nbrDirs, count) of
            ([], 1) => [Geom3d.unitX]
          | ([], 2) => [Geom3d.unitX, Geom3d.negVec3 Geom3d.unitX]
          | ([], 3) =>
              [Geom3d.vec3 (1.0, 0.0, 0.0),
               Geom3d.vec3 (~0.5, 0.8660254, 0.0),
               Geom3d.vec3 (~0.5, ~0.8660254, 0.0)]
          | ([], 4) =>
              [Geom3d.vec3 (1.0, 1.0, 1.0),
               Geom3d.vec3 (1.0, ~1.0, ~1.0),
               Geom3d.vec3 (~1.0, 1.0, ~1.0),
               Geom3d.vec3 (~1.0, ~1.0, 1.0)]
          | ([d0], _) =>
              let
                val (u, w1, w2) = orthoBasis d0
              in
                if count = 1 then
                  [Geom3d.addVec3 (Geom3d.scale3 (~0.3333, u), Geom3d.scale3 (0.9428, w1))]
                else
                  List.tabulate (count, fn k =>
                    let val phi = 2.0 * Math.pi * Real.fromInt k / Real.fromInt count
                    in
                      Geom3d.addVec3 (Geom3d.scale3 (~0.3333, u),
                        Geom3d.addVec3 (Geom3d.scale3 (0.9428 * Math.cos phi, w1),
                                        Geom3d.scale3 (0.9428 * Math.sin phi, w2)))
                    end)
              end
          | ([d0, d1], 1) =>
              let
                val bis = Geom3d.negVec3 (Geom3d.addVec3 (Geom3d.normalize3 d0, Geom3d.normalize3 d1))
                val dir = if Geom3d.norm3 bis < 1.0e~6 then #2 (orthoBasis d0) else bis
              in
                [dir]
              end
          | ([d0, d1], _) =>
              let
                val bis = Geom3d.negVec3 (Geom3d.addVec3 (Geom3d.normalize3 d0, Geom3d.normalize3 d1))
                val bUnit = if Geom3d.norm3 bis < 1.0e~6 then #2 (orthoBasis d0) else Geom3d.normalize3 bis
                val perp = Geom3d.normalize3 (Geom3d.cross3 (d0, d1))
                val (_, w1, w2) = orthoBasis bUnit
                val pUnit = if Geom3d.norm3 perp < 1.0e~6 then w1 else perp
                val qRaw = Geom3d.cross3 (bUnit, pUnit)
                val qUnit = if Geom3d.norm3 qRaw < 1.0e~6 then w2 else Geom3d.normalize3 qRaw
              in
                if count = 2 then
                  [Geom3d.addVec3 (Geom3d.scale3 (0.577, bUnit), Geom3d.scale3 (0.816, pUnit)),
                   Geom3d.addVec3 (Geom3d.scale3 (0.577, bUnit), Geom3d.scale3 (~0.816, pUnit))]
                else
                  List.tabulate (count, fn k =>
                    let val phi = 2.0 * Math.pi * Real.fromInt k / Real.fromInt count
                    in Geom3d.addVec3 (Geom3d.scale3 (0.5, bUnit),
                         Geom3d.addVec3 (Geom3d.scale3 (0.866 * Math.cos phi, pUnit),
                                         Geom3d.scale3 (0.866 * Math.sin phi, qUnit)))
                    end)
              end
          | _ =>
              let
                val sumD = List.foldl (fn (d, acc) => Geom3d.addVec3 (acc, Geom3d.normalize3 d))
                  Geom3d.zeroVec3 nbrDirs
                val opp = Geom3d.negVec3 sumD
                val base = if Geom3d.norm3 opp < 1.0e~6 then Geom3d.unitZ else Geom3d.normalize3 opp
              in
                if count = 1 then [base]
                else
                  let val (u, w1, w2) = orthoBasis base
                  in
                    List.tabulate (count, fn k =>
                      let val phi = 2.0 * Math.pi * Real.fromInt k / Real.fromInt count
                      in Geom3d.addVec3 (Geom3d.scale3 (0.6, u),
                           Geom3d.addVec3 (Geom3d.scale3 (0.8 * Math.cos phi, w1),
                                           Geom3d.scale3 (0.8 * Math.sin phi, w2)))
                      end)
                  end
              end
    in
      List.map ptFromDir dirs
    end

  fun addHydrogens {explicitOnly : bool, addCoords : bool} (m : t) : t =
    let
      val n = atomCount m
      val bld = Builder.new ()
      val () = Builder.setTitle (bld, #title m)
      val () = List.app (fn (k, v) => Builder.setProp (bld, k, v)) (#props m)
      val () = List.app (fn sg => Builder.addStereoGroup (bld, sg)) (#stereoGroups m)
      val () = Builder.setSanitizeState (bld, #sanitizeState m)

      val newHForAtom = Array.array (n, 0)
      val totalNewH = ref 0

      fun copyHeavy i =
        if i >= n then ()
        else
          let
            val at = Vector.sub (#atoms m, i)
            val addCnt =
              if explicitOnly then #explicitH at
              else #explicitH at + #implicitH at
            val addCnt' = if addCnt < 0 then 0 else addCnt
            val at' = {
              atomicNum = #atomicNum at,
              formalCharge = #formalCharge at,
              isotope = #isotope at,
              explicitH = 0,
              implicitH = if explicitOnly then #implicitH at else 0,
              radicals = #radicals at,
              aromatic = #aromatic at,
              hybridization = #hybridization at,
              stereo = #stereo at,
              cip = #cip at,
              atomMap = #atomMap at,
              props = #props at
            }
          in
            ignore (Builder.addAtom (bld, at'));
            Array.update (newHForAtom, i, addCnt');
            totalNewH := !totalNewH + addCnt';
            copyHeavy (i + 1)
          end
      val () = copyHeavy 0

      val oldM = bondCount m
      fun copyBonds b =
        if b >= oldM then ()
        else
          (ignore (Builder.addBond (bld, Vector.sub (#bonds m, b)));
           copyBonds (b + 1))
      val () = copyBonds 0

      val hAtomTemplate : atom = {
        atomicNum = 1,
        formalCharge = 0,
        isotope = NONE,
        explicitH = 0,
        implicitH = 0,
        radicals = 0,
        aromatic = false,
        hybridization = S,
        stereo = AtomStereoNone,
        cip = NONE,
        atomMap = NONE,
        props = []
      }

      val hParentArr = Array.array (!totalNewH, 0)
      val hIdx = ref 0
      fun addHAtoms i =
        if i >= n then ()
        else
          let
            val cnt = Array.sub (newHForAtom, i)
            fun addOne k =
              if k >= cnt then ()
              else
                let
                  val hid = Builder.addAtom (bld, hAtomTemplate)
                  val hBond : bond = {
                    src = i,
                    dst = hid,
                    order = Single,
                    aromatic = false,
                    conjugated = false,
                    stereo = BondStereoNone,
                    cip = NONE,
                    dir = DirNone,
                    stereoAtoms = NONE
                  }
                in
                  ignore (Builder.addBond (bld, hBond));
                  Array.update (hParentArr, !hIdx, i);
                  hIdx := !hIdx + 1;
                  addOne (k + 1)
                end
          in
            addOne 0;
            addHAtoms (i + 1)
          end
      val () = addHAtoms 0

      val () =
        List.app (fn conf =>
          let
            val oldCoords = #coords conf
            val hCoords = Array.array (!totalNewH, Geom3d.origin3)
            val cursor = ref 0
            fun fillCoords i =
              if i >= n then ()
              else
                let val cnt = Array.sub (newHForAtom, i)
                in
                  if cnt > 0 then
                    let
                      val pPos = Vector.sub (oldCoords, i)
                      val pts =
                        if addCoords then
                          let
                            val nbrDirs = List.map (fn (nbr, _) =>
                              Geom3d.diff3 (Vector.sub (oldCoords, nbr), pPos))
                              (Vector.sub (#adj m, i))
                            val z = #atomicNum (Vector.sub (#atoms m, i))
                            val bLen =
                              if #is3d conf then ChemElement.covalentRadius z + ChemElement.covalentRadius 1
                              else 1.0
                          in
                            placeHPositions (#is3d conf, pPos, nbrDirs, bLen, cnt)
                          end
                        else
                          List.tabulate (cnt, fn _ => Geom3d.origin3)
                      fun storePts [] = ()
                        | storePts (pt :: rest) =
                            (Array.update (hCoords, !cursor, pt);
                             cursor := !cursor + 1;
                             storePts rest)
                    in
                      storePts pts
                    end
                  else ();
                  fillCoords (i + 1)
                end
            val () = fillCoords 0
            val newVec = Vector.tabulate (n + !totalNewH, fn idx =>
              if idx < n then Vector.sub (oldCoords, idx)
              else Array.sub (hCoords, idx - n))
          in
            Builder.setConformer (bld, {id = #id conf, is3d = #is3d conf, coords = newVec})
          end) (#conformers m)

      val () =
        case #ringInfo m of
          NONE => ()
        | SOME ri =>
            let
              val aMem = Vector.tabulate (n + !totalNewH, fn idx =>
                if idx < n then Vector.sub (#atomRingMembership ri, idx) else false)
              val bMem = Vector.tabulate (oldM + !totalNewH, fn idx =>
                if idx < oldM then Vector.sub (#bondRingMembership ri, idx) else false)
            in
              Builder.setRingInfo (bld, SOME {
                sssr = #sssr ri,
                relevantCycles = #relevantCycles ri,
                atomRingMembership = aMem,
                bondRingMembership = bMem
              })
            end
    in
      Builder.freeze bld
    end

  fun flipTetra (TetraCW) = TetraCCW
    | flipTetra (TetraCCW) = TetraCW
    | flipTetra s = s

  fun removeHydrogens {keepChiral : bool, keepIsotopes : bool, keepMapped : bool} (m : t) : t =
    let
      val n = atomCount m
      val bCnt = bondCount m
      val protectedByStereo = Array.array (n, false)
      val () =
        if keepChiral then
          (Vector.app (fn bd =>
             case #stereoAtoms bd of
               SOME (a1, a2) =>
                 (if a1 >= 0 andalso a1 < n then Array.update (protectedByStereo, a1, true) else ();
                  if a2 >= 0 andalso a2 < n then Array.update (protectedByStereo, a2, true) else ())
             | NONE => ()) (#bonds m);
           List.app (fn sg =>
             List.app (fn a =>
               if a >= 0 andalso a < n then Array.update (protectedByStereo, a, true) else ())
               (#atoms sg)) (#stereoGroups m))
        else ()

      val removeFlag = Array.array (n, false)
      val addedExpH = Array.array (n, 0)
      val addedImpH = Array.array (n, 0)
      val flipCount = Array.array (n, 0)

      fun checkH a =
        if a >= n then ()
        else
          let
            val at = Vector.sub (#atoms m, a)
            val nbrs = Vector.sub (#adj m, a)
          in
            if #atomicNum at = 1
               andalso #formalCharge at = 0
               andalso #radicals at = 0
               andalso #explicitH at = 0
               andalso #implicitH at = 0
               andalso not (keepIsotopes andalso isSome (#isotope at))
               andalso not (keepMapped andalso isSome (#atomMap at))
               andalso not (Array.sub (protectedByStereo, a))
               andalso List.length nbrs = 1
            then
              let
                val (p, bId) = hd nbrs
                val pAt = Vector.sub (#atoms m, p)
                val bd = Vector.sub (#bonds m, bId)
                val chiralBlock =
                  keepChiral andalso (#stereo pAt <> AtomStereoNone orelse #dir bd <> DirNone)
              in
                if #atomicNum pAt <> 1 andalso #order bd = Single andalso not chiralBlock then
                  let
                    val () = Array.update (removeFlag, a, true)
                    val isUnsan = (#sanitizeState m = Unsanitized)
                    val isAromDonor15 =
                      #aromatic pAt andalso (#atomicNum pAt = 7 orelse #atomicNum pAt = 15 orelse #atomicNum pAt = 33)
                    val () =
                      if isUnsan orelse isAromDonor15 then
                        Array.update (addedExpH, p, Array.sub (addedExpH, p) + 1)
                      else
                        Array.update (addedImpH, p, Array.sub (addedImpH, p) + 1)
                    val pNbrs = Vector.sub (#adj m, p)
                  in
                    if List.length pNbrs = 4 andalso (#stereo pAt = TetraCW orelse #stereo pAt = TetraCCW) then
                      let
                        fun findIdx (_, []) = 0
                          | findIdx (k, (x, _) :: rest) = if x = a then k else findIdx (k + 1, rest)
                        val idx = findIdx (0, pNbrs)
                      in
                        if (3 - idx) mod 2 = 1 then
                          Array.update (flipCount, p, Array.sub (flipCount, p) + 1)
                        else ()
                      end
                    else ()
                  end
                else ()
              end
            else ();
            checkH (a + 1)
          end
      val () = checkH 0

      val oldToNewAtom = Array.array (n, ~1)
      val newToOldAtomDyn = DynArray.new (n, 0)
      fun mapAtoms a =
        if a >= n then ()
        else
          (if not (Array.sub (removeFlag, a)) then
             (Array.update (oldToNewAtom, a, DynArray.length newToOldAtomDyn);
              DynArray.push (newToOldAtomDyn, a))
           else ();
           mapAtoms (a + 1))
      val () = mapAtoms 0
      val newN = DynArray.length newToOldAtomDyn

      val oldToNewBond = Array.array (bCnt, ~1)
      val keptBondsCount = ref 0
      val bld = Builder.new ()
      val () = Builder.setTitle (bld, #title m)
      val () = List.app (fn (k, v) => Builder.setProp (bld, k, v)) (#props m)
      val () = Builder.setSanitizeState (bld, #sanitizeState m)

      fun addKeptAtoms newIdx =
        if newIdx >= newN then ()
        else
          let
            val oldA = DynArray.sub (newToOldAtomDyn, newIdx)
            val at = Vector.sub (#atoms m, oldA)
            val st' =
              if #explicitH at + #implicitH at + Array.sub (addedExpH, oldA) + Array.sub (addedImpH, oldA) > 1 then
                AtomStereoNone
              else if Array.sub (flipCount, oldA) mod 2 = 1 then
                flipTetra (#stereo at)
              else
                #stereo at
            val at' = {
              atomicNum = #atomicNum at,
              formalCharge = #formalCharge at,
              isotope = #isotope at,
              explicitH = #explicitH at + Array.sub (addedExpH, oldA),
              implicitH = #implicitH at + Array.sub (addedImpH, oldA),
              radicals = #radicals at,
              aromatic = #aromatic at,
              hybridization = #hybridization at,
              stereo = st',
              cip = #cip at,
              atomMap = #atomMap at,
              props = #props at
            }
          in
            ignore (Builder.addAtom (bld, at'));
            addKeptAtoms (newIdx + 1)
          end
      val () = addKeptAtoms 0

      fun addKeptBonds b =
        if b >= bCnt then ()
        else
          let
            val bd = Vector.sub (#bonds m, b)
            val u' = Array.sub (oldToNewAtom, #src bd)
            val v' = Array.sub (oldToNewAtom, #dst bd)
          in
            if u' >= 0 andalso v' >= 0 then
              let
                fun findOtherKept (center, otherEnd, removedS) =
                  let
                    val cands = List.mapPartial (fn (nbr, _) =>
                      if nbr <> otherEnd andalso nbr <> removedS then
                        let val nn = Array.sub (oldToNewAtom, nbr)
                        in if nn >= 0 then SOME nn else NONE
                        end
                      else NONE) (Vector.sub (#adj m, center))
                  in
                    case cands of
                      [alt] => SOME alt
                    | _ => NONE
                  end
                fun flipCisTrans StereoCis = StereoTrans
                  | flipCisTrans StereoTrans = StereoCis
                  | flipCisTrans StereoZ = StereoTrans
                  | flipCisTrans StereoE = StereoCis
                  | flipCisTrans st = st
                val (st', cip', sa') =
                  case #stereoAtoms bd of
                    NONE => (#stereo bd, #cip bd, NONE)
                  | SOME (s1, s2) =>
                      let
                        val uOld = #src bd
                        val vOld = #dst bd
                        val (s1', s2') =
                          if s1 >= 0 andalso s1 < n andalso isSome (bondBetween (m, uOld, s1)) then (s1, s2)
                          else if s2 >= 0 andalso s2 < n andalso isSome (bondBetween (m, uOld, s2)) then (s2, s1)
                          else (s1, s2)
                        val ns1 = if s1' >= 0 andalso s1' < n then Array.sub (oldToNewAtom, s1') else ~1
                        val ns2 = if s2' >= 0 andalso s2' < n then Array.sub (oldToNewAtom, s2') else ~1
                      in
                        if ns1 >= 0 andalso ns2 >= 0 then
                          (#stereo bd, #cip bd, SOME (ns1, ns2))
                        else
                          let
                            val (r1Opt, f1) =
                              if ns1 >= 0 then (SOME ns1, false)
                              else (findOtherKept (uOld, vOld, s1'), true)
                            val (r2Opt, f2) =
                              if ns2 >= 0 then (SOME ns2, false)
                              else (findOtherKept (vOld, uOld, s2'), true)
                          in
                            case (r1Opt, r2Opt) of
                              (SOME a1, SOME a2) =>
                                let
                                  val flipped = (f1 <> f2)
                                  val newSt = if flipped then flipCisTrans (#stereo bd) else #stereo bd
                                in
                                  (newSt, #cip bd, SOME (a1, a2))
                                end
                            | _ =>
                                (if #stereo bd = StereoCis orelse #stereo bd = StereoTrans then
                                   (BondStereoNone, NONE, NONE)
                                 else (#stereo bd, #cip bd, NONE))
                          end
                      end
                val bd' = {
                  src = u',
                  dst = v',
                  order = #order bd,
                  aromatic = #aromatic bd,
                  conjugated = #conjugated bd,
                  stereo = st',
                  cip = cip',
                  dir = #dir bd,
                  stereoAtoms = sa'
                }
                val nbId = Builder.addBond (bld, bd')
              in
                keptBondsCount := !keptBondsCount + 1;
                Array.update (oldToNewBond, b, nbId)
              end
            else ();
            addKeptBonds (b + 1)
          end
      val () = addKeptBonds 0

      val () =
        List.app (fn sg =>
          let
            val atoms' = List.mapPartial (fn a =>
              let val na = Array.sub (oldToNewAtom, a)
              in if na >= 0 then SOME na else NONE
              end) (#atoms sg)
          in
            if List.null atoms' then ()
            else Builder.addStereoGroup (bld, {kind = #kind sg, atoms = atoms'})
          end) (#stereoGroups m)

      val () =
        List.app (fn conf =>
          let
            val coords' = Vector.tabulate (newN, fn newIdx =>
              Vector.sub (#coords conf, DynArray.sub (newToOldAtomDyn, newIdx)))
          in
            Builder.setConformer (bld, {id = #id conf, is3d = #is3d conf, coords = coords'})
          end) (#conformers m)

      val () =
        case #ringInfo m of
          NONE => ()
        | SOME ri =>
            let
              fun remapCycle {atoms, bonds} =
                {
                  atoms = List.map (fn a => Array.sub (oldToNewAtom, a)) atoms,
                  bonds = List.map (fn b => Array.sub (oldToNewBond, b)) bonds
                }
              val sssr' = List.map remapCycle (#sssr ri)
              val rel' = List.map remapCycle (#relevantCycles ri)
              val aMem = Vector.tabulate (newN, fn newIdx =>
                Vector.sub (#atomRingMembership ri, DynArray.sub (newToOldAtomDyn, newIdx)))
              val newM = !keptBondsCount
              val bArr = Array.array (newM, false)
              val () =
                Vector.appi (fn (oldB, inR) =>
                  let val nb = Array.sub (oldToNewBond, oldB)
                  in if nb >= 0 then Array.update (bArr, nb, inR) else ()
                  end) (#bondRingMembership ri)
            in
              Builder.setRingInfo (bld, SOME {
                sssr = sssr',
                relevantCycles = rel',
                atomRingMembership = aMem,
                bondRingMembership = Array.vector bArr
              })
            end
    in
      Builder.freeze bld
    end

  fun splitFragments (m : t) : t list =
    let
      val n = atomCount m
    in
      if n = 0 then []
      else
        let
          val compOf = Array.array (n, ~1)
          val compCount = ref 0
          val q = DynArray.new (16, 0)

          fun bfs start =
            let
              val cid = !compCount
              val () = compCount := cid + 1
              val () = Array.update (compOf, start, cid)
              val () = DynArray.clear q
              val () = DynArray.push (q, start)
              fun loop head =
                if head >= DynArray.length q then ()
                else
                  let
                    val u = DynArray.sub (q, head)
                  in
                    List.app (fn (v, _) =>
                      if Array.sub (compOf, v) < 0 then
                        (Array.update (compOf, v, cid);
                         DynArray.push (q, v))
                      else ()) (Vector.sub (#adj m, u));
                    loop (head + 1)
                  end
            in
              loop 0
            end

          fun findComps a =
            if a >= n then ()
            else (if Array.sub (compOf, a) < 0 then bfs a else (); findComps (a + 1))
          val () = findComps 0
          val k = !compCount
        in
          if k = 1 then [m]
          else
            let
              val compAtoms = Array.array (k, [])
              fun collectA a =
                if a < 0 then ()
                else
                  let val c = Array.sub (compOf, a)
                  in Array.update (compAtoms, c, a :: Array.sub (compAtoms, c)); collectA (a - 1)
                  end
              val () = collectA (n - 1)

              val compBonds = Array.array (k, [])
              val bCnt = bondCount m
              fun collectB b =
                if b < 0 then ()
                else
                  let
                    val bd = Vector.sub (#bonds m, b)
                    val c = Array.sub (compOf, #src bd)
                  in
                    Array.update (compBonds, c, b :: Array.sub (compBonds, c));
                    collectB (b - 1)
                  end
              val () = collectB (bCnt - 1)

              val globalToLocal = Array.array (n, 0)
              val globalToLocalBond = Array.array (bCnt, ~1)
              fun buildComp c =
                let
                  val atomsList = Array.sub (compAtoms, c)
                  val bondsList = Array.sub (compBonds, c)
                  val bld = Builder.new ()
                  val () = Builder.setTitle (bld, #title m)
                  val () = List.app (fn (pk, pv) => Builder.setProp (bld, pk, pv)) (#props m)
                  val () = Builder.setSanitizeState (bld, #sanitizeState m)
                  val () = List.app (fn oldA =>
                    let val locId = Builder.addAtom (bld, Vector.sub (#atoms m, oldA))
                    in Array.update (globalToLocal, oldA, locId)
                    end) atomsList
                  val () = List.app (fn oldB =>
                    let
                      val bd = Vector.sub (#bonds m, oldB)
                      val sa' =
                        case #stereoAtoms bd of
                          NONE => NONE
                        | SOME (s1, s2) =>
                            if s1 >= 0 andalso s1 < n andalso s2 >= 0 andalso s2 < n
                               andalso Array.sub (compOf, s1) = c andalso Array.sub (compOf, s2) = c
                            then SOME (Array.sub (globalToLocal, s1), Array.sub (globalToLocal, s2))
                            else NONE
                      val bd' = {
                        src = Array.sub (globalToLocal, #src bd),
                        dst = Array.sub (globalToLocal, #dst bd),
                        order = #order bd,
                        aromatic = #aromatic bd,
                        conjugated = #conjugated bd,
                        stereo = #stereo bd,
                        cip = #cip bd,
                        dir = #dir bd,
                        stereoAtoms = sa'
                      }
                      val locB = Builder.addBond (bld, bd')
                    in
                      Array.update (globalToLocalBond, oldB, locB)
                    end) bondsList
                  val () =
                    case #ringInfo m of
                      NONE => ()
                    | SOME ri =>
                        let
                          fun cycleInComp {atoms, bonds = _} =
                            case atoms of
                              a0 :: _ => Array.sub (compOf, a0) = c
                            | [] => false
                          fun remapCycle {atoms, bonds} = {
                            atoms = List.map (fn a => Array.sub (globalToLocal, a)) atoms,
                            bonds = List.map (fn b => Array.sub (globalToLocalBond, b)) bonds
                          }
                          val sssr' = List.map remapCycle (List.filter cycleInComp (#sssr ri))
                          val rel' = List.map remapCycle (List.filter cycleInComp (#relevantCycles ri))
                          val aMem = Vector.fromList (List.map (fn oldA =>
                            Vector.sub (#atomRingMembership ri, oldA)) atomsList)
                          val bMem = Vector.fromList (List.map (fn oldB =>
                            Vector.sub (#bondRingMembership ri, oldB)) bondsList)
                        in
                          Builder.setRingInfo (bld, SOME {
                            sssr = sssr',
                            relevantCycles = rel',
                            atomRingMembership = aMem,
                            bondRingMembership = bMem
                          })
                        end
                  val () =
                    List.app (fn sg =>
                      let
                        val sgAtoms = List.mapPartial (fn a =>
                          if Array.sub (compOf, a) = c then SOME (Array.sub (globalToLocal, a))
                          else NONE) (#atoms sg)
                      in
                        if List.null sgAtoms then ()
                        else Builder.addStereoGroup (bld, {kind = #kind sg, atoms = sgAtoms})
                      end) (#stereoGroups m)
                  val () =
                    List.app (fn conf =>
                      let
                        val coords' = Vector.fromList (List.map (fn oldA =>
                          Vector.sub (#coords conf, oldA)) atomsList)
                      in
                        Builder.setConformer (bld, {id = #id conf, is3d = #is3d conf, coords = coords'})
                      end) (#conformers m)
                in
                  Builder.freeze bld
                end
            in
              List.tabulate (k, buildComp)
            end
        end
    end

  fun combine (m1 : t, m2 : t) : t =
    let
      val n1 = atomCount m1
      val n2 = atomCount m2
    in
      if n1 = 0 andalso List.null (#props m1) andalso #title m1 = "" then m2
      else if n2 = 0 andalso List.null (#props m2) andalso #title m2 = "" then m1
      else
        let
          val bld = Builder.new ()
          val () =
            if #title m1 <> "" then Builder.setTitle (bld, #title m1)
            else Builder.setTitle (bld, #title m2)
          val () = List.app (fn (k, v) => Builder.setProp (bld, k, v)) (#props m1)
          val () = List.app (fn (k, v) => Builder.setProp (bld, k, v)) (#props m2)
          val st =
            case (#sanitizeState m1, #sanitizeState m2) of
              (Sanitized a1, Sanitized a2) => if a1 = a2 then Sanitized a1 else Unsanitized
            | _ => Unsanitized
          val () = Builder.setSanitizeState (bld, st)

          val () = Vector.app (fn at => ignore (Builder.addAtom (bld, at))) (#atoms m1)
          val () = Vector.app (fn at => ignore (Builder.addAtom (bld, at))) (#atoms m2)
          val () = Vector.app (fn bd => ignore (Builder.addBond (bld, bd))) (#bonds m1)
          val () = Vector.app (fn bd =>
            let
              val sa' =
                case #stereoAtoms bd of
                  NONE => NONE
                | SOME (s1, s2) =>
                    if s1 >= 0 andalso s1 < n2 andalso s2 >= 0 andalso s2 < n2 then
                      SOME (s1 + n1, s2 + n1)
                    else NONE
            in
              ignore (Builder.addBond (bld, {
                src = #src bd + n1,
                dst = #dst bd + n1,
                order = #order bd,
                aromatic = #aromatic bd,
                conjugated = #conjugated bd,
                stereo = #stereo bd,
                cip = #cip bd,
                dir = #dir bd,
                stereoAtoms = sa'
              }))
            end) (#bonds m2)

          val () =
            case (#ringInfo m1, #ringInfo m2) of
              (SOME ri1, SOME ri2) =>
                let
                  val b1 = bondCount m1
                  val b2 = bondCount m2
                  fun shiftCycle {atoms, bonds} = {
                    atoms = List.map (fn a => a + n1) atoms,
                    bonds = List.map (fn b => b + b1) bonds
                  }
                  val aMem = Vector.tabulate (n1 + n2, fn i =>
                    if i < n1 then Vector.sub (#atomRingMembership ri1, i)
                    else Vector.sub (#atomRingMembership ri2, i - n1))
                  val bMem = Vector.tabulate (b1 + b2, fn i =>
                    if i < b1 then Vector.sub (#bondRingMembership ri1, i)
                    else Vector.sub (#bondRingMembership ri2, i - b1))
                in
                  Builder.setRingInfo (bld, SOME {
                    sssr = #sssr ri1 @ List.map shiftCycle (#sssr ri2),
                    relevantCycles = #relevantCycles ri1 @ List.map shiftCycle (#relevantCycles ri2),
                    atomRingMembership = aMem,
                    bondRingMembership = bMem
                  })
                end
            | _ => ()

          val () = List.app (fn sg => Builder.addStereoGroup (bld, sg)) (#stereoGroups m1)
          val () = List.app (fn sg =>
            Builder.addStereoGroup (bld, {
              kind = #kind sg,
              atoms = List.map (fn a => a + n1) (#atoms sg)
            })) (#stereoGroups m2)

          val () =
            if n1 = 0 then
              List.app (fn c => Builder.setConformer (bld, c)) (#conformers m2)
            else if n2 = 0 then
              List.app (fn c => Builder.setConformer (bld, c)) (#conformers m1)
            else
              List.app (fn c1 =>
                case List.find (fn c2 => #id c2 = #id c1) (#conformers m2) of
                  NONE => ()
                | SOME c2 =>
                    let
                      val merged = Vector.tabulate (n1 + n2, fn i =>
                        if i < n1 then Vector.sub (#coords c1, i)
                        else Vector.sub (#coords c2, i - n1))
                    in
                      Builder.setConformer (bld, {
                        id = #id c1,
                        is3d = #is3d c1 orelse #is3d c2,
                        coords = merged
                      })
                    end) (#conformers m1)
        in
          Builder.freeze bld
        end
    end

  fun toGraphCsr (m : t) : GraphCsr.t =
    let
      val edges = Vector.foldri (fn (_, bd, acc) => (#src bd, #dst bd) :: acc) [] (#bonds m)
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = atomCount m,
        edges = edges
      }
    end

  fun toGraph (m : t) : (atom, bond) Graph.t =
    let
      val nodes = Vector.foldri (fn (_, at, acc) => at :: acc) [] (#atoms m)
      val edges = Vector.foldri (fn (_, bd, acc) => (#src bd, #dst bd, bd) :: acc) [] (#bonds m)
    in
      Graph.fromEdges Graph.Undirected {nodes = nodes, edges = edges}
    end

  fun fromGraph (g : (atom, bond) Graph.t) : t =
    let
      val bld = Builder.new ()
      val nodeMapRef = ref IntMap.empty
      val () =
        List.app (fn (nid, at) =>
          let val aid = Builder.addAtom (bld, at)
          in nodeMapRef := IntMap.insert (!nodeMapRef, nid, aid)
          end) (Graph.nodes g)
      val nm = !nodeMapRef
      val () =
        List.app (fn (_, info) =>
          let
            val u =
              case IntMap.find (nm, #src info) of
                SOME x => x
              | NONE => ChemError.fail (ChemError.Format, "MOL-GRAPH-SRC", "missing source node")
            val v =
              case IntMap.find (nm, #dst info) of
                SOME x => x
              | NONE => ChemError.fail (ChemError.Format, "MOL-GRAPH-DST", "missing dest node")
            val bd = #data info
            val sa' =
              case #stereoAtoms bd of
                NONE => NONE
              | SOME (s1, s2) =>
                  (case (IntMap.find (nm, s1), IntMap.find (nm, s2)) of
                     (SOME a1, SOME a2) => SOME (a1, a2)
                   | _ => NONE)
          in
            ignore (Builder.addBond (bld, {
              src = u,
              dst = v,
              order = #order bd,
              aromatic = #aromatic bd,
              conjugated = #conjugated bd,
              stereo = #stereo bd,
              cip = #cip bd,
              dir = #dir bd,
              stereoAtoms = sa'
            }))
          end) (Graph.edges g)
    in
      Builder.freeze bld
    end
end
