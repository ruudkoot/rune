(* Molecular standardization, salt stripping, uncharging, functional-group
   normalization, metal disconnection, tautomer enumeration and canonicalization,
   Bemis-Murcko scaffolds, and BRICS/RECAP fragmentation.

   Implements: CHEM_STANDARDIZE *)
structure ChemStandardize :> CHEM_STANDARDIZE =
struct
  (* ---- Helpers ---- *)

  fun ensureSanitized (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions mol

  fun sanitizeIfWasSanitized (origSan : ChemMol.sanitize_state, mol : ChemMol.t) : ChemMol.t =
    case origSan of
      ChemMol.Unsanitized => mol
    | ChemMol.Sanitized model =>
        ChemPerceive.sanitize {
          aromaticity = model,
          assignCip = #assignCip ChemPerceive.defaultOptions,
          kekulizeCheck = #kekulizeCheck ChemPerceive.defaultOptions,
          limits = #limits ChemPerceive.defaultOptions
        } mol

  fun trySanitize (mol : ChemMol.t) : ChemMol.t option =
    SOME (ChemPerceive.sanitize ChemPerceive.defaultOptions mol)
    handle ChemError.Error _ => NONE

  fun isMetal (z : int) : bool =
    z = 3 orelse z = 4
    orelse (z >= 11 andalso z <= 13)
    orelse (z >= 19 andalso z <= 31)
    orelse (z >= 37 andalso z <= 50)
    orelse (z >= 55 andalso z <= 84)
    orelse (z >= 87 andalso z <= 116)

  fun heavyAtomCount (mol : ChemMol.t) : int =
    let
      val n = ChemMol.atomCount mol
      fun loop (a, acc) =
        if a >= n then acc
        else if #atomicNum (ChemMol.atom (mol, a)) <> 1 then loop (a + 1, acc + 1)
        else loop (a + 1, acc)
    in
      loop (0, 0)
    end

  fun hasCarbon (mol : ChemMol.t) : bool =
    let
      val n = ChemMol.atomCount mol
      fun loop a =
        if a >= n then false
        else if #atomicNum (ChemMol.atom (mol, a)) = 6 then true
        else loop (a + 1)
    in
      loop 0
    end

  fun nonAromaticValence (ord : ChemMol.bond_order) : int =
    case ord of
      ChemMol.Single => 1
    | ChemMol.Double => 2
    | ChemMol.Triple => 3
    | ChemMol.Quadruple => 4
    | ChemMol.Aromatic => 1
    | ChemMol.Dative => 1
    | ChemMol.Hydrogen => 0
    | ChemMol.BondAny => 1

  fun explicitBondValence (mol : ChemMol.t, a : ChemMol.atom_id) : int =
    List.foldl (fn ((_, b), acc) =>
      acc + nonAromaticValence (#order (ChemMol.bond (mol, b))))
      0 (ChemMol.neighbors (mol, a))

  fun hasAromaticBond (mol : ChemMol.t) : bool =
    let
      val m = ChemMol.bondCount mol
      fun loop b =
        if b >= m then false
        else if #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic then true
        else loop (b + 1)
    in
      loop 0
    end

  fun rebuildFromEdits (mol : ChemMol.t,
                        atomsArr : ChemMol.atom array,
                        bondsArr : ChemMol.bond array,
                        keepAtom : bool array,
                        keepBond : bool array,
                        clearArom : bool) : ChemMol.t =
    let
      val n = Array.length atomsArr
      val m = Array.length bondsArr
      val oldToNew = Array.array (n, ~1)
      val newToOld = DynArray.new (n, 0)
      fun mapA a =
        if a >= n then ()
        else
          (if Array.sub (keepAtom, a) then
             (Array.update (oldToNew, a, DynArray.length newToOld);
              DynArray.push (newToOld, a))
           else ();
           mapA (a + 1))
      val () = mapA 0
      val newN = DynArray.length newToOld
      val bld = ChemMol.Builder.new ()
      val () = ChemMol.Builder.setTitle (bld, ChemMol.title mol)
      val () = List.app (fn (k, v) => ChemMol.Builder.setProp (bld, k, v)) (ChemMol.props mol)
      val () = ChemMol.Builder.setSanitizeState (bld, ChemMol.Unsanitized)
      val () = ChemMol.Builder.setRingInfo (bld, NONE)

      fun addA i =
        if i >= newN then ()
        else
          let
            val oldA = DynArray.sub (newToOld, i)
            val at = Array.sub (atomsArr, oldA)
            val at' =
              if clearArom then
                {
                  atomicNum = #atomicNum at,
                  formalCharge = #formalCharge at,
                  isotope = #isotope at,
                  explicitH = #explicitH at,
                  implicitH = 0,
                  radicals = #radicals at,
                  aromatic = false,
                  hybridization = ChemMol.HybUnspecified,
                  stereo = #stereo at,
                  cip = NONE,
                  atomMap = #atomMap at,
                  props = #props at
                }
              else at
          in
            ignore (ChemMol.Builder.addAtom (bld, at'));
            addA (i + 1)
          end
      val () = addA 0

      fun addB b =
        if b >= m then ()
        else
          (if Array.sub (keepBond, b) then
             let
               val bd = Array.sub (bondsArr, b)
               val u' = Array.sub (oldToNew, #src bd)
               val v' = Array.sub (oldToNew, #dst bd)
             in
               if u' >= 0 andalso v' >= 0 then
                 let
                   val sa' =
                     case #stereoAtoms bd of
                       NONE => NONE
                     | SOME (s1, s2) =>
                         let
                           val ns1 = Array.sub (oldToNew, s1)
                           val ns2 = Array.sub (oldToNew, s2)
                         in
                           if ns1 >= 0 andalso ns2 >= 0 then SOME (ns1, ns2) else NONE
                         end
                   val bd' = {
                     src = u',
                     dst = v',
                     order = #order bd,
                     aromatic = if clearArom then false else #aromatic bd,
                     conjugated = if clearArom then false else #conjugated bd,
                     stereo = #stereo bd,
                     cip = if clearArom then NONE else #cip bd,
                     dir = #dir bd,
                     stereoAtoms = sa'
                   }
                 in
                   ignore (ChemMol.Builder.addBond (bld, bd'))
                 end
               else ()
             end
           else ();
           addB (b + 1))
      val () = addB 0

      val () =
        List.app (fn sg =>
          let
            val atoms' = List.mapPartial (fn a =>
              let val na = Array.sub (oldToNew, a)
              in if na >= 0 then SOME na else NONE
              end) (#atoms sg)
          in
            if List.null atoms' then ()
            else ChemMol.Builder.addStereoGroup (bld, {kind = #kind sg, atoms = atoms'})
          end) (ChemMol.stereoGroups mol)

      val () =
        List.app (fn conf =>
          let
            val coords' = Vector.tabulate (newN, fn newIdx =>
              Vector.sub (#coords conf, DynArray.sub (newToOld, newIdx)))
          in
            ChemMol.Builder.setConformer (bld, {
              id = #id conf,
              is3d = #is3d conf,
              coords = coords'
            })
          end) (ChemMol.conformers mol)
    in
      ChemMol.Builder.freeze bld
    end

  fun setAtomFields (at : ChemMol.atom, q : int, expH : int, impH : int,
                     arom : bool, stereo : ChemMol.atom_stereo) : ChemMol.atom =
    {
      atomicNum = #atomicNum at,
      formalCharge = q,
      isotope = #isotope at,
      explicitH = expH,
      implicitH = impH,
      radicals = #radicals at,
      aromatic = arom,
      hybridization = #hybridization at,
      stereo = stereo,
      cip = NONE,
      atomMap = #atomMap at,
      props = #props at
    }

  (* ---- Canonical Graph Key (SMILES-free isomorphism invariant) ---- *)

  fun canonicalGraphKey (mol0 : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol0
    in
      if n = 0 then ""
      else
        let
          val mol = ensureSanitized mol0
          val ranks = ChemPerceive.canonicalRanks {breakTies = true, includeStereo = false} mol
          val inv = Array.array (n, 0)
          val () = Vector.appi (fn (a, r) => Array.update (inv, r, a)) ranks
          val buf = CharBuf.new 128
          fun emitAtoms r =
            if r >= n then ()
            else
              let
                val a = Array.sub (inv, r)
                val at = ChemMol.atom (mol, a)
                val totH = #explicitH at + #implicitH at
                val iso = Option.getOpt (#isotope at, 0)
              in
                CharBuf.pushString (buf,
                  Int.toString (#atomicNum at) ^ "," ^ Int.toString (#formalCharge at)
                  ^ "," ^ Int.toString totH ^ "," ^ Int.toString iso
                  ^ "," ^ Int.toString (#radicals at)
                  ^ "," ^ (if #aromatic at then "1" else "0") ^ ";");
                emitAtoms (r + 1)
              end
          val () = emitAtoms 0
          val m = ChemMol.bondCount mol
          fun ordInt ChemMol.Single = 1
            | ordInt ChemMol.Double = 2
            | ordInt ChemMol.Triple = 3
            | ordInt ChemMol.Quadruple = 4
            | ordInt ChemMol.Aromatic = 5
            | ordInt ChemMol.Dative = 6
            | ordInt ChemMol.Hydrogen = 7
            | ordInt ChemMol.BondAny = 8
          val bonds =
            List.tabulate (m, fn b =>
              let
                val bd = ChemMol.bond (mol, b)
                val ru = Vector.sub (ranks, #src bd)
                val rv = Vector.sub (ranks, #dst bd)
                val (u, v) = if ru <= rv then (ru, rv) else (rv, ru)
              in
                (u, v, ordInt (#order bd), if #aromatic bd then 1 else 0)
              end)
          val sortedBonds =
            ListSort.sort (fn ((u1, v1, o1, a1), (u2, v2, o2, a2)) =>
              case Int.compare (u1, u2) of
                EQUAL =>
                  (case Int.compare (v1, v2) of
                     EQUAL =>
                       (case Int.compare (o1, o2) of
                          EQUAL => Int.compare (a1, a2)
                        | ord => ord)
                   | ord => ord)
              | ord => ord) bonds
          val () = CharBuf.pushChar (buf, #"|")
          val () =
            List.app (fn (u, v, o1, a1) =>
              CharBuf.pushString (buf,
                Int.toString u ^ "-" ^ Int.toString v ^ ":" ^ Int.toString o1 ^ ":" ^ Int.toString a1 ^ ";"))
              sortedBonds
        in
          CharBuf.toString buf
        end
    end

  (* ---- 1. largestFragment ---- *)

  fun cmpFragmentBetter (m1 : ChemMol.t, m2 : ChemMol.t) : order =
    case Int.compare (heavyAtomCount m2, heavyAtomCount m1) of
      EQUAL =>
        (case Int.compare (ChemMol.atomCount m2, ChemMol.atomCount m1) of
           EQUAL =>
             (case Int.compare (ChemMol.bondCount m2, ChemMol.bondCount m1) of
                EQUAL => String.compare (canonicalGraphKey m1, canonicalGraphKey m2)
              | ord => ord)
         | ord => ord)
    | ord => ord

  fun largestFragment (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.splitFragments mol of
      [] => ChemMol.empty
    | [single] => single
    | f :: rest =>
        let
          val best = List.foldl (fn (cand, cur) =>
            case cmpFragmentBetter (cand, cur) of
              LESS => cand
            | _ => cur) f rest
        in
          sanitizeIfWasSanitized (ChemMol.sanitizeState mol, best)
        end

  (* ---- 2. stripSalts ---- *)

  val commonSaltSpecs : ((int * int * int * bool) list * (int * int * int * bool) list) list = [
    ([(9,0,0,false)],[]),
    ([(17,0,0,false)],[]),
    ([(35,0,0,false)],[]),
    ([(53,0,0,false)],[]),
    ([(8,0,0,false)],[]),
    ([(7,0,0,false)],[]),
    ([(16,0,0,false)],[]),
    ([(1,1,0,false)],[]),
    ([(8,~1,1,false)],[]),
    ([(8,~2,0,false)],[]),
    ([(7,1,4,false)],[]),
    ([(16,~1,1,false)],[]),
    ([(16,~2,0,false)],[]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(16,0,0,false),(8,0,0,false),(8,~1,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(16,0,0,false),(8,0,0,false),(8,~1,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(16,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(16,0,0,false),(8,~1,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(16,0,0,false),(8,~1,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(15,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(15,0,0,false),(8,~1,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(15,0,0,false),(8,~1,0,false),(8,~1,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(15,0,0,false),(8,~1,0,false),(8,~1,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(1,4,1,false)]),
    ([(8,0,0,false),(7,1,0,false),(8,~1,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(7,1,0,false),(8,~1,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(7,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false)]),
    ([(8,0,0,false),(7,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false)]),
    ([(8,0,0,false),(17,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(8,0,0,false),(17,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(8,0,0,false),(17,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,1,false)]),
    ([(8,0,0,false),(17,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,1,false)]),
    ([(8,0,0,false),(35,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(8,0,0,false),(35,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(8,0,0,false),(53,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(8,0,0,false),(53,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(9,0,0,false),(5,~1,0,false),(9,0,0,false),(9,0,0,false),(9,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false)]),
    ([(9,0,0,false),(15,~1,0,false),(9,0,0,false),(9,0,0,false),(9,0,0,false),(9,0,0,false),(9,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(1,5,1,false),(1,6,1,false)]),
    ([(8,0,0,false),(5,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false)]),
    ([(7,~1,0,false),(7,1,0,false),(7,~1,0,false)],[(0,1,2,false),(1,2,2,false)]),
    ([(6,0,0,false),(7,0,0,false)],[(0,1,3,false)]),
    ([(6,~1,0,false),(7,0,0,false)],[(0,1,3,false)]),
    ([(7,0,0,false),(6,0,0,false),(16,0,0,false)],[(0,1,3,false),(1,2,1,false)]),
    ([(7,0,0,false),(6,0,0,false),(16,~1,0,false)],[(0,1,3,false),(1,2,1,false)]),
    ([(7,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,3,false),(1,2,1,false)]),
    ([(7,0,0,false),(6,0,0,false),(8,~1,0,false)],[(0,1,3,false),(1,2,1,false)]),
    ([(7,0,0,false),(7,0,0,false)],[(0,1,3,false)]),
    ([(8,0,0,false),(8,0,0,false)],[(0,1,2,false)]),
    ([(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(0,2,1,false)]),
    ([(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(0,2,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,2,false),(2,4,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,2,false),(2,4,1,false)]),
    ([(9,0,0,false),(6,0,0,false),(9,0,0,false),(9,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(9,0,0,false),(6,0,0,false),(9,0,0,false),(9,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(17,0,0,false),(6,0,0,false),(17,0,0,false),(17,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(17,0,0,false),(6,0,0,false),(17,0,0,false),(17,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(3,5,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(3,5,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(3,5,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,2,false),(4,6,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(4,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(4,5,1,false),(4,6,1,false),(6,7,2,false),(6,8,1,false),(4,9,1,false),(9,10,1,false),(10,11,2,false),(10,12,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,1,false),(3,5,1,false),(5,6,1,false),(5,7,1,false),(7,8,2,false),(7,9,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,5,true),(4,5,5,true),(5,6,5,true),(6,7,5,true),(7,8,5,true),(8,3,5,true)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,5,true),(4,5,5,true),(5,6,5,true),(6,7,5,true),(7,8,5,true),(8,3,5,true)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,5,true),(4,5,5,true),(5,6,5,true),(6,7,5,true),(7,8,5,true),(8,3,5,true),(8,9,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,~1,0,false),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,5,true),(4,5,5,true),(5,6,5,true),(6,7,5,true),(7,8,5,true),(8,3,5,true),(8,9,1,false)]),
    ([(6,0,0,false),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(6,0,0,false),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,2,false),(1,4,1,false)]),
    ([(9,0,0,false),(6,0,0,false),(9,0,0,false),(9,0,0,false),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(4,5,2,false),(4,6,2,false),(4,7,1,false)]),
    ([(9,0,0,false),(6,0,0,false),(9,0,0,false),(9,0,0,false),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false),(4,5,2,false),(4,6,2,false),(4,7,1,false)]),
    ([(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false),(6,0,0,true),(6,0,0,true)],[(0,1,5,true),(1,2,5,true),(2,3,5,true),(3,4,1,false),(4,5,2,false),(4,6,2,false),(4,7,1,false),(3,8,5,true),(8,9,5,true),(9,0,5,true)]),
    ([(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false),(6,0,0,true),(6,0,0,true)],[(0,1,5,true),(1,2,5,true),(2,3,5,true),(3,4,1,false),(4,5,2,false),(4,6,2,false),(4,7,1,false),(3,8,5,true),(8,9,5,true),(9,0,5,true)]),
    ([(6,0,0,false),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,0,0,false),(6,0,0,true),(6,0,0,true)],[(0,1,1,false),(1,2,5,true),(2,3,5,true),(3,4,5,true),(4,5,1,false),(5,6,2,false),(5,7,2,false),(5,8,1,false),(4,9,5,true),(9,10,5,true),(10,1,5,true)]),
    ([(6,0,0,false),(6,0,0,true),(6,0,0,true),(6,0,0,true),(6,0,0,true),(16,0,0,false),(8,0,0,false),(8,0,0,false),(8,~1,0,false),(6,0,0,true),(6,0,0,true)],[(0,1,1,false),(1,2,5,true),(2,3,5,true),(3,4,5,true),(4,5,1,false),(5,6,2,false),(5,7,2,false),(5,8,1,false),(4,9,5,true),(9,10,5,true),(10,1,5,true)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(3,5,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,~1,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(3,5,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false)],[(0,1,2,false),(1,2,1,false),(1,3,1,false),(3,4,2,false),(3,5,1,false),(5,6,2,false),(5,7,1,false)]),
    ([(6,0,0,false),(7,0,0,false)],[(0,1,1,false)]),
    ([(6,0,0,false),(7,1,3,false)],[(0,1,1,false)]),
    ([(6,0,0,false),(7,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false)]),
    ([(6,0,0,false),(7,1,2,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false)]),
    ([(6,0,0,false),(7,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false)]),
    ([(6,0,0,false),(7,1,1,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(7,0,0,false)],[(0,1,1,false),(1,2,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(7,1,3,false)],[(0,1,1,false),(1,2,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(7,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(2,5,1,false),(5,6,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(7,1,1,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(2,5,1,false),(5,6,1,false)]),
    ([(7,0,0,false),(6,0,0,false),(6,0,0,false),(7,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false)]),
    ([(7,1,3,false),(6,0,0,false),(6,0,0,false),(7,0,0,false),(7,1,3,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false)]),
    ([(6,0,0,false),(8,0,0,false)],[(0,1,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false)]),
    ([(8,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,1,false),(3,4,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(7,0,0,false)],[(0,1,1,false),(1,2,3,false)]),
    ([(6,0,0,false),(16,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,2,false)]),
    ([(6,0,0,false),(7,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(3,4,2,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(7,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,1,false),(3,4,1,false),(3,5,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(4,0,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(4,5,1,false),(5,0,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false)]),
    ([(6,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false),(8,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(4,5,1,false)]),
    ([(17,0,0,false),(6,0,0,false),(17,0,0,false)],[(0,1,1,false),(1,2,1,false)]),
    ([(17,0,0,false),(6,0,0,false),(17,0,0,false),(17,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false)]),
    ([(17,0,0,false),(6,0,0,false),(17,0,0,false),(17,0,0,false),(17,0,0,false)],[(0,1,1,false),(1,2,1,false),(1,3,1,false),(1,4,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(4,5,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,1,false),(2,3,1,false),(3,4,1,false),(4,5,1,false),(5,0,1,false)]),
    ([(6,0,0,false),(6,0,0,false),(8,0,0,false),(8,0,0,false),(6,0,0,false),(6,0,0,false)],[(0,1,1,false),(1,2,2,false),(1,3,1,false),(3,4,1,false),(4,5,1,false)])
  ]

  fun buildSaltMol (atomsSpec, bondsSpec) : ChemMol.t =
    let
      val b = ChemMol.Builder.new ()
      fun decOrd 1 = ChemMol.Single
        | decOrd 2 = ChemMol.Double
        | decOrd 3 = ChemMol.Triple
        | decOrd 4 = ChemMol.Quadruple
        | decOrd 5 = ChemMol.Aromatic
        | decOrd _ = ChemMol.Single
      val () = List.app (fn (z, q, eh, ar) =>
        ignore (ChemMol.Builder.addAtom (b, {
          atomicNum = z, formalCharge = q, isotope = NONE,
          explicitH = eh, implicitH = 0, radicals = 0, aromatic = ar,
          hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone,
          cip = NONE, atomMap = NONE, props = []
        }))) atomsSpec
      val () = List.app (fn (u, v, oCode, ar) =>
        ignore (ChemMol.Builder.addBond (b, {
          src = u, dst = v, order = decOrd oCode, aromatic = ar, conjugated = ar,
          stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE
        }))) bondsSpec
    in
      ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze b)
    end

  val saltCanonSetRef : unit StringMap.map option ref = ref NONE

  fun getSaltCanonSet () : unit StringMap.map =
    case !saltCanonSetRef of
      SOME mp => mp
    | NONE =>
        let
          val mp =
            List.foldl (fn (spec, acc) =>
              let
                val mol = buildSaltMol spec
                val key = canonicalGraphKey mol
              in
                StringMap.insert (acc, key, ())
              end
              handle ChemError.Error _ => acc)
              StringMap.empty commonSaltSpecs
        in
          saltCanonSetRef := SOME mp;
          mp
        end

  fun isSaltOrSolvent (frag : ChemMol.t) : bool =
    let
      val hc = heavyAtomCount frag
    in
      if hc = 0 then true
      else if hc = 1 then
        let
          val n = ChemMol.atomCount frag
          fun findHeavy a =
            if a >= n then false
            else
              let val z = #atomicNum (ChemMol.atom (frag, a))
              in
                if z = 1 then findHeavy (a + 1)
                else z <> 6
              end
        in
          findHeavy 0
        end
      else
        let
          val fSan = ensureSanitized frag
          val key = canonicalGraphKey fSan
          val saltSet = getSaltCanonSet ()
        in
          Option.isSome (StringMap.find (saltSet, key))
        end
        handle ChemError.Error _ => false
    end

  fun stripSalts (mol : ChemMol.t) : ChemMol.t =
    let
      val frags = ChemMol.splitFragments mol
    in
      case frags of
        [] => ChemMol.empty
      | [single] => single
      | _ =>
          let
            val kept = List.filter (fn f => not (isSaltOrSolvent f)) frags
            val chosenList =
              if not (List.null kept) then kept
              else
                let
                  val organics = List.filter hasCarbon frags
                  val pool = if List.null organics then frags else organics
                  val best = List.foldl (fn (cand, cur) =>
                    case cmpFragmentBetter (cand, cur) of
                      LESS => cand
                    | _ => cur) (hd pool) (tl pool)
                in
                  [best]
                end
            val merged =
              List.foldl (fn (f, acc) =>
                if ChemMol.atomCount acc = 0 then f else ChemMol.combine (acc, f))
                ChemMol.empty chosenList
          in
            sanitizeIfWasSanitized (ChemMol.sanitizeState mol, merged)
          end
    end

  (* ---- 3. disconnectMetals ---- *)

  fun disconnectMetals (mol : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 orelse m = 0 then mol
      else
        let
          val origSan = ChemMol.sanitizeState mol
          val workMol =
            if hasAromaticBond mol then
              (ChemPerceive.kekulize {clearAromaticFlags = true} mol
               handle ChemError.Error _ => mol)
            else mol
          val atomsArr = Array.tabulate (n, fn a => ChemMol.atom (workMol, a))
          val bondsArr = Array.tabulate (m, fn b => ChemMol.bond (workMol, b))
          val keepAtom = Array.array (n, true)
          val keepBond = Array.array (m, true)
          val anyDisconnected = ref false

          fun processBond b =
            if b >= m then ()
            else
              let
                val bd = Array.sub (bondsArr, b)
                val u = #src bd
                val v = #dst bd
                val au = Array.sub (atomsArr, u)
                val av = Array.sub (atomsArr, v)
                val zu = #atomicNum au
                val zv = #atomicNum av
                val mu = isMetal zu
                val mv = isMetal zv
              in
                if mu <> mv then
                  let
                    val (metalId, ligandId) = if mu then (u, v) else (v, u)
                    val ord = #order bd
                  in
                    if ord <> ChemMol.Dative andalso ord <> ChemMol.Hydrogen then
                      let
                        val delta =
                          case ord of
                            ChemMol.Single => 1
                          | ChemMol.Double => 2
                          | ChemMol.Triple => 3
                          | ChemMol.Quadruple => 4
                          | ChemMol.Aromatic => 1
                          | _ => 1
                        val mat = Array.sub (atomsArr, metalId)
                        val lat = Array.sub (atomsArr, ligandId)
                      in
                        anyDisconnected := true;
                        Array.update (keepBond, b, false);
                        Array.update (atomsArr, metalId,
                          setAtomFields (mat, #formalCharge mat + delta,
                            #explicitH mat, #implicitH mat, #aromatic mat, ChemMol.AtomStereoNone));
                        Array.update (atomsArr, ligandId,
                          setAtomFields (lat, #formalCharge lat - delta,
                            #explicitH lat, #implicitH lat, #aromatic lat, ChemMol.AtomStereoNone))
                      end
                    else ()
                  end
                else ();
                processBond (b + 1)
              end
          val () = processBond 0
        in
          if not (!anyDisconnected) then mol
          else
            let
              val rebuilt = rebuildFromEdits (workMol, atomsArr, bondsArr, keepAtom, keepBond, true)
            in
              case origSan of
                ChemMol.Sanitized model =>
                  (ChemPerceive.sanitize {
                     aromaticity = model,
                     assignCip = #assignCip ChemPerceive.defaultOptions,
                     kekulizeCheck = #kekulizeCheck ChemPerceive.defaultOptions,
                     limits = #limits ChemPerceive.defaultOptions
                   } rebuilt
                   handle ChemError.Error _ => rebuilt)
              | ChemMol.Unsanitized =>
                  (case trySanitize rebuilt of
                     SOME s => s
                   | NONE => rebuilt)
            end
        end
    end

  (* ---- 4. normalize ---- *)

  fun normalize (mol : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then mol
      else
        let
          val atomsArr = Array.tabulate (n, fn a => ChemMol.atom (mol, a))
          val bondsArr = Array.tabulate (m, fn b => ChemMol.bond (mol, b))

          fun adjOf a = ChemMol.neighbors (mol, a)

          fun atomTotalH (a : int) : int =
            let
              val at = Array.sub (atomsArr, a)
              val expN =
                List.foldl (fn ((nbr, _), acc) =>
                  if #atomicNum (Array.sub (atomsArr, nbr)) = 1 then acc + 1 else acc)
                  0 (adjOf a)
            in
              #explicitH at + #implicitH at + expN
            end

          fun atomExpVal (a : int) : int =
            List.foldl (fn ((_, b), acc) =>
              acc + nonAromaticValence (#order (Array.sub (bondsArr, b))))
              0 (adjOf a)

          fun setBondOrder (b : int, ord : ChemMol.bond_order) : unit =
            let val bd = Array.sub (bondsArr, b)
            in
              Array.update (bondsArr, b, {
                src = #src bd,
                dst = #dst bd,
                order = ord,
                aromatic = if ord = ChemMol.Aromatic then true else false,
                conjugated = #conjugated bd,
                stereo = #stereo bd,
                cip = #cip bd,
                dir = #dir bd,
                stereoAtoms = #stereoAtoms bd
              })
            end

          fun setCharge (a : int, q : int) : unit =
            let val at = Array.sub (atomsArr, a)
            in
              Array.update (atomsArr, a,
                setAtomFields (at, q, #explicitH at, #implicitH at, #aromatic at, #stereo at))
            end

          fun isTerminalOxygen (a : int, reqCharge : int) : bool =
            let val at = Array.sub (atomsArr, a)
            in
              #atomicNum at = 8
              andalso #formalCharge at = reqCharge
              andalso List.length (adjOf a) = 1
              andalso atomTotalH a = 0
            end

          fun isTerminalNitrogen (a : int, reqCharge : int) : bool =
            let val at = Array.sub (atomsArr, a)
            in
              #atomicNum at = 7
              andalso #formalCharge at = reqCharge
              andalso List.length (adjOf a) = 1
              andalso atomTotalH a = 0
            end

          fun runPass () : bool =
            let
              val changed = ref false
              fun scanA a =
                if a >= n then ()
                else
                  let
                    val at = Array.sub (atomsArr, a)
                    val z = #atomicNum at
                    val q = #formalCharge at
                    val nbrs = adjOf a
                    val deg = List.length nbrs
                  in
                    (* 1. Pentavalent nitro / N-oxide: N(=O) with total valence >= 5 or aromatic deg 3 -> [N+]([O-]) *)
                    (if z = 7 andalso q = 0 then
                       let
                         val hasAromB = List.exists (fn (_, b) =>
                           #order (Array.sub (bondsArr, b)) = ChemMol.Aromatic orelse #aromatic (Array.sub (bondsArr, b))) nbrs
                         val ev = atomExpVal a + #explicitH at + #implicitH at
                       in
                         if ev >= 5 orelse (hasAromB andalso deg = 3) then
                           case List.find (fn (nbr, b) =>
                             #order (Array.sub (bondsArr, b)) = ChemMol.Double
                             andalso isTerminalOxygen (nbr, 0)) nbrs of
                             SOME (oId, bId) =>
                               (setBondOrder (bId, ChemMol.Single);
                                setCharge (a, 1);
                                setCharge (oId, ~1);
                                changed := true)
                           | NONE => ()
                         else ()
                       end
                     else ());

                    (* 2. Charge-separated sulfoxide / sulfone / phosphine oxide / phosphate: [S+,P+]([O-]) -> S=O / P=O *)
                    (let
                       val atNow = Array.sub (atomsArr, a)
                       val qNow = #formalCharge atNow
                     in
                       if ((z = 16 andalso (deg = 3 orelse deg = 4))
                           orelse (z = 15 andalso deg = 4)
                           orelse ((z = 17 orelse z = 35 orelse z = 53) andalso deg >= 2 andalso deg <= 4))
                          andalso qNow >= 1
                          andalso atomTotalH a = 0
                       then
                         case List.find (fn (nbr, b) =>
                           #order (Array.sub (bondsArr, b)) = ChemMol.Single
                           andalso isTerminalOxygen (nbr, ~1)) nbrs of
                           SOME (oId, bId) =>
                             (setBondOrder (bId, ChemMol.Double);
                              setCharge (a, qNow - 1);
                              setCharge (oId, 0);
                              changed := true)
                         | NONE => ()
                       else ()
                     end);

                    (* 3. Carbocation-oxyanion recombination [C+]([O-]) -> C=O *)
                    (let
                       val atNow = Array.sub (atomsArr, a)
                       val qNow = #formalCharge atNow
                     in
                       if z = 6 andalso qNow = 1 andalso deg = 3 andalso atomTotalH a = 0 then
                         case List.find (fn (nbr, b) =>
                           #order (Array.sub (bondsArr, b)) = ChemMol.Single
                           andalso isTerminalOxygen (nbr, ~1)) nbrs of
                           SOME (oId, bId) =>
                             (setBondOrder (bId, ChemMol.Double);
                              setCharge (a, 0);
                              setCharge (oId, 0);
                              changed := true)
                         | NONE => ()
                       else ()
                     end);

                    (* 4. Azide / Diazo normalization:
                          (a) X=N#N -> X=[N+]=[N-]
                          (b) [X-]-[N+]#N -> X=[N+]=[N-] *)
                    (if z = 7 andalso deg = 2 andalso atomTotalH a = 0 then
                       (case nbrs of
                          [(n1, b1), (n2, b2)] =>
                            let
                              val atNow = Array.sub (atomsArr, a)
                              val qNow = #formalCharge atNow
                              val azideDid = ref false
                              fun tryAzideDiazo (termN, bTerm, otherA, bOther) =
                                if isTerminalNitrogen (termN, 0)
                                   andalso #order (Array.sub (bondsArr, bTerm)) = ChemMol.Triple
                                then
                                  let
                                    val oat = Array.sub (atomsArr, otherA)
                                    val oz = #atomicNum oat
                                    val oq = #formalCharge oat
                                    val oOrd = #order (Array.sub (bondsArr, bOther))
                                  in
                                    if qNow = 0 andalso oq = 0 andalso oOrd = ChemMol.Double
                                       andalso (oz = 6 orelse oz = 7) then
                                      (setBondOrder (bTerm, ChemMol.Double);
                                       setCharge (a, 1);
                                       setCharge (termN, ~1);
                                       azideDid := true;
                                       changed := true)
                                    else if qNow = 1 andalso oq = ~1 andalso oOrd = ChemMol.Single
                                            andalso (oz = 6 orelse oz = 7) then
                                      (setBondOrder (bOther, ChemMol.Double);
                                       setBondOrder (bTerm, ChemMol.Double);
                                       setCharge (otherA, 0);
                                       setCharge (a, 1);
                                       setCharge (termN, ~1);
                                       azideDid := true;
                                       changed := true)
                                    else ()
                                  end
                                else ()
                            in
                              tryAzideDiazo (n1, b1, n2, b2);
                              if not (!azideDid) then tryAzideDiazo (n2, b2, n1, b1) else ()
                            end
                        | _ => ())
                     else ());

                    scanA (a + 1)
                  end
              val () = scanA 0
            in
              !changed
            end

          fun fixpoint iter =
            if iter >= 16 then ()
            else if runPass () then fixpoint (iter + 1)
            else ()
          val () = fixpoint 0

          val keepAtom = Array.array (n, true)
          val keepBond = Array.array (m, true)
          val hasAr = hasAromaticBond mol
          val rebuilt = rebuildFromEdits (mol, atomsArr, bondsArr, keepAtom, keepBond, not hasAr)
        in
          ChemPerceive.sanitize ChemPerceive.defaultOptions rebuilt
        end
    end

  (* ---- 5. uncharge ---- *)

  fun maxNeutralValence (z : int) : int option =
    case ChemElement.defaultValences z of
      [] => NONE
    | vs => SOME (List.foldl Int.max 0 vs)

  fun canNeutralizePositive (mol : ChemMol.t, atomsArr : ChemMol.atom array, a : int) : bool =
    let
      val at = Array.sub (atomsArr, a)
      val z = #atomicNum at
      val q = #formalCharge at
    in
      if q <= 0 then false
      else
        let
          val expN =
            List.foldl (fn ((nbr, _), acc) =>
              if #atomicNum (Array.sub (atomsArr, nbr)) = 1 then acc + 1 else acc)
              0 (ChemMol.neighbors (mol, a))
          val totH = #explicitH at + #implicitH at + expN
        in
          totH >= 1
        end
    end

  fun hasAdjacentPositive (mol : ChemMol.t, atomsArr : ChemMol.atom array, a : int) : bool =
    List.exists (fn (nbr, _) => #formalCharge (Array.sub (atomsArr, nbr)) > 0)
      (ChemMol.neighbors (mol, a))

  fun hasAdjacentNegative (mol : ChemMol.t, atomsArr : ChemMol.atom array, a : int) : bool =
    List.exists (fn (nbr, _) => #formalCharge (Array.sub (atomsArr, nbr)) < 0)
      (ChemMol.neighbors (mol, a))

  fun canAcceptProton (mol : ChemMol.t, atomsArr : ChemMol.atom array, a : int) : bool =
    let
      val at = Array.sub (atomsArr, a)
      val z = #atomicNum at
      val q = #formalCharge at
    in
      if q >= 0 orelse z = 0 orelse isMetal z then false
      else if hasAdjacentPositive (mol, atomsArr, a) then false
      else
        case maxNeutralValence z of
          NONE => false
        | SOME maxV =>
            let
              val expV = explicitBondValence (mol, a)
              val expH = #explicitH at
              val impH = #implicitH at
              val aromBonus =
                if #aromatic at andalso not (z = 7 orelse z = 15 orelse z = 33) then 1
                else 0
            in
              expV + expH + impH + aromBonus + 1 <= maxV
            end
    end

  fun uncharge (mol0 : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol0
    in
      if n = 0 then mol0
      else
        let
          val mol = ensureSanitized mol0
          val m = ChemMol.bondCount mol
          val atomsArr = Array.tabulate (n, fn a => ChemMol.atom (mol, a))
          val bondsArr = Array.tabulate (m, fn b => ChemMol.bond (mol, b))
          val keepAtom = Array.array (n, true)
          val keepBond = Array.array (m, true)

          fun isRemovableExplicitH (h : int) : bool =
            Array.sub (keepAtom, h) andalso
            let val hat = Array.sub (atomsArr, h)
            in
              #atomicNum hat = 1
              andalso #formalCharge hat = 0
              andalso #radicals hat = 0
              andalso not (isSome (#isotope hat))
              andalso not (isSome (#atomMap hat))
            end

          fun removeOneHFrom (a : int) : bool =
            let val at = Array.sub (atomsArr, a)
            in
              if #explicitH at > 0 then
                (Array.update (atomsArr, a,
                   setAtomFields (at, #formalCharge at, #explicitH at - 1, #implicitH at,
                     #aromatic at, #stereo at));
                 true)
              else if #implicitH at > 0 then
                (Array.update (atomsArr, a,
                   setAtomFields (at, #formalCharge at, #explicitH at, #implicitH at - 1,
                     #aromatic at, #stereo at));
                 true)
              else
                case List.find (fn (nbr, _) => isRemovableExplicitH nbr)
                       (ChemMol.neighbors (mol, a)) of
                  SOME (hId, bId) =>
                    (Array.update (keepAtom, hId, false);
                     Array.update (keepBond, bId, false);
                     Array.update (atomsArr, a,
                       setAtomFields (at, #formalCharge at, #explicitH at, #implicitH at,
                         #aromatic at, ChemMol.AtomStereoNone));
                     true)
                | NONE => false
            end

          (* Step 1: Neutralize positive atoms that have hydrogens *)
          fun neutralizePos a =
            if a >= n then ()
            else
              let
                fun step () =
                  if canNeutralizePositive (mol, atomsArr, a) then
                    if removeOneHFrom a then
                      let val at = Array.sub (atomsArr, a)
                      in
                        Array.update (atomsArr, a,
                          setAtomFields (at, #formalCharge at - 1, #explicitH at, #implicitH at,
                            #aromatic at, #stereo at));
                        step ()
                      end
                    else ()
                  else ()
              in
                step ();
                neutralizePos (a + 1)
              end
          val () = neutralizePos 0

          (* Step 2: Compute connected components to track un-neutralizable positive charge per component
             (excluding local zwitterionic + next to - like nitro/sulfoxide/N-oxide/azide) *)
          val compOf = Array.array (n, ~1)
          val compCount = ref 0
          val () =
            let
              val q = DynArray.new (16, 0)
              fun bfs start =
                let
                  val cid = !compCount
                  val () = compCount := cid + 1
                  val () = Array.update (compOf, start, cid)
                  val () = DynArray.clear q
                  val () = DynArray.push (q, start)
                  fun loop h =
                    if h >= DynArray.length q then ()
                    else
                      let val u = DynArray.sub (q, h)
                      in
                        List.app (fn (v, b) =>
                          if Array.sub (keepAtom, v) andalso Array.sub (keepBond, b)
                             andalso Array.sub (compOf, v) < 0 then
                            (Array.update (compOf, v, cid); DynArray.push (q, v))
                          else ()) (ChemMol.neighbors (mol, u));
                        loop (h + 1)
                      end
                in
                  loop 0
                end
              fun scan a =
                if a >= n then ()
                else
                  (if Array.sub (keepAtom, a) andalso Array.sub (compOf, a) < 0 then bfs a else ();
                   scan (a + 1))
            in
              scan 0
            end

          val k = !compCount
          val compNegBudget = Array.array (k, 0)
          val () =
            let
              val compPos = Array.array (k, 0)
              val compNegCount = Array.array (k, 0)
              fun sumCharges a =
                if a >= n then ()
                else
                  (if Array.sub (keepAtom, a) then
                     let
                       val c = Array.sub (compOf, a)
                       val q = #formalCharge (Array.sub (atomsArr, a))
                     in
                       if q > 0 andalso not (hasAdjacentNegative (mol, atomsArr, a)) then
                         Array.update (compPos, c, Array.sub (compPos, c) + q)
                       else if q < 0 andalso not (hasAdjacentPositive (mol, atomsArr, a)) then
                         Array.update (compNegCount, c, Array.sub (compNegCount, c) + (~q))
                       else ()
                     end
                   else ();
                   sumCharges (a + 1))
              val () = sumCharges 0
              fun setBudgets c =
                if c >= k then ()
                else
                  let
                    val p = Array.sub (compPos, c)
                    val ng = Array.sub (compNegCount, c)
                  in
                    (* Keep at least p units of negative charge to balance fixed quaternary + centers *)
                    Array.update (compNegBudget, c, Int.max (0, ng - p));
                    setBudgets (c + 1)
                  end
            in
              setBudgets 0
            end

          (* Step 3: Neutralize eligible negative charges within component budget *)
          fun neutralizeNeg a =
            if a >= n then ()
            else
              (if Array.sub (keepAtom, a) then
                 let val c = Array.sub (compOf, a)
                 in
                   let
                     fun step () =
                       if Array.sub (compNegBudget, c) > 0
                          andalso canAcceptProton (mol, atomsArr, a)
                       then
                         let
                           val at = Array.sub (atomsArr, a)
                           val expH' = if #aromatic at then #explicitH at + 1 else #explicitH at
                           val impH' = if #aromatic at then #implicitH at else #implicitH at + 1
                         in
                           Array.update (compNegBudget, c, Array.sub (compNegBudget, c) - 1);
                           Array.update (atomsArr, a,
                             setAtomFields (at, #formalCharge at + 1, expH', impH',
                               #aromatic at, #stereo at));
                           step ()
                         end
                       else ()
                   in
                     step ()
                   end
                 end
               else ();
               neutralizeNeg (a + 1))
          val () = neutralizeNeg 0

          val hasAr = hasAromaticBond mol
          val rebuilt = rebuildFromEdits (mol, atomsArr, bondsArr, keepAtom, keepBond, not hasAr)
        in
          ChemPerceive.sanitize ChemPerceive.defaultOptions rebuilt
        end
    end

  (* ---- 6. reionize ---- *)

  val acidGroupsRaw : (int * string * string) list = [
    (0, "[O;X2;H1][S;X4](=[O;X1])(=[O;X1])[#6,#7,#8]", "[O;X1;-1][S;X4](=[O;X1])(=[O;X1])[#6,#7,#8]"),
    (1, "[O;X2;H1][P;X4](=[O;X1])", "[O;X1;-1][P;X4](=[O;X1])"),
    (2, "[O;X2;H1][S;X3](=[O;X1])", "[O;X1;-1][S;X3](=[O;X1])"),
    (3, "[O;X2;H1][C;X3](=[O;X1])[C;X4]([F,Cl,Br])[F,Cl,Br]", "[O;X1;-1][C;X3](=[O;X1])[C;X4]([F,Cl,Br])[F,Cl,Br]"),
    (4, "[O;X2;H1][C;X3](=[O;X1])", "[O;X1;-1][C;X3](=[O;X1])"),
    (5, "[n;H1]1nnnc1", "[n;-1]1nnnc1"),
    (5, "[n;H1]1nncn1", "[n;-1]1nncn1"),
    (5, "[n;H1]1nnnn1", "[n;-1]1nnnn1"),
    (6, "[N;X3;H1,H2][S;X4](=[O;X1])(=[O;X1])", "[N;X2;-1][S;X4](=[O;X1])(=[O;X1])"),
    (7, "[N;X3;H1]([C;X3]=[O;X1])[C;X3]=[O;X1]", "[N;X2;-1]([C;X3]=[O;X1])[C;X3]=[O;X1]"),
    (8, "[S;X2;H1]c", "[S;X1;-1]c"),
    (9, "[O;X2;H1]c", "[O;X1;-1]c"),
    (10, "[S;X2;H1][C;X4]", "[S;X1;-1][C;X4]"),
    (11, "[O;X2;H1][N;X2]=[C;X3]", "[O;X1;-1][N;X2]=[C;X3]"),
    (12, "[n;H1]", "[n;-1]"),
    (13, "[O;X2;H1][C;X4]", "[O;X1;-1][C;X4]"),
    (14, "[N;X3;H1,H2][C;X3]=[O;X1]", "[N;X2;-1][C;X3]=[O;X1]"),
    (15, "[N;X3;H1,H2]c", "[N;X2;-1]c"),
    (16, "[N;X3;H1,H2][C;X4]", "[N;X2;-1][C;X4]"),
    (17, "[C;X2;H1]#[C;X2]", "[C;X1;-1]#[C;X2]")
  ]

  val compiledAcidPairsRef : (int * ChemSmarts.pattern * ChemSmarts.pattern) list option ref = ref NONE

  fun getAcidPairs () : (int * ChemSmarts.pattern * ChemSmarts.pattern) list =
    case !compiledAcidPairsRef of
      SOME ps => ps
    | NONE =>
        let
          val ps = List.map (fn (r, pSmi, dSmi) =>
            (r, ChemSmarts.compile pSmi, ChemSmarts.compile dSmi)) acidGroupsRaw
        in
          compiledAcidPairsRef := SOME ps;
          ps
        end

  fun reionize (mol0 : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol0
    in
      if n = 0 then mol0
      else
        let
          val pairs = getAcidPairs ()

          fun step (curMol : ChemMol.t, itersLeft : int) : ChemMol.t =
            if itersLeft <= 0 then curMol
            else
              let
                val curN = ChemMol.atomCount curMol
                val bestProtRank = Array.array (curN, 1000000)
                val bestDeprotRank = Array.array (curN, ~1)

                val () =
                  List.app (fn (rank, pPat, dPat) =>
                    (List.app (fn mp =>
                       case mp of
                         [] => ()
                       | a :: _ =>
                           if rank < Array.sub (bestProtRank, a) then
                             Array.update (bestProtRank, a, rank)
                           else ()) (ChemSmarts.matches (pPat, curMol));
                     List.app (fn mp =>
                       case mp of
                         [] => ()
                       | a :: _ =>
                           if Array.sub (bestDeprotRank, a) < 0 orelse rank < Array.sub (bestDeprotRank, a) then
                             Array.update (bestDeprotRank, a, rank)
                           else ()) (ChemSmarts.matches (dPat, curMol)))) pairs

                (* Find strongest protonated site (smallest rank) and weakest deprotonated site (largest rank) *)
                fun findBestProt (a, bestOpt) =
                  if a >= curN then bestOpt
                  else
                    let val r = Array.sub (bestProtRank, a)
                    in
                      if r >= 1000000 orelse #formalCharge (ChemMol.atom (curMol, a)) <> 0 then
                        findBestProt (a + 1, bestOpt)
                      else
                        case bestOpt of
                          NONE => findBestProt (a + 1, SOME (a, r))
                        | SOME (_, br) =>
                            if r < br then findBestProt (a + 1, SOME (a, r))
                            else findBestProt (a + 1, bestOpt)
                    end

                fun findWeakestDeprot (a, bestOpt) =
                  if a >= curN then bestOpt
                  else
                    let val r = Array.sub (bestDeprotRank, a)
                    in
                      if r < 0 orelse #formalCharge (ChemMol.atom (curMol, a)) >= 0 then
                        findWeakestDeprot (a + 1, bestOpt)
                      else
                        case bestOpt of
                          NONE => findWeakestDeprot (a + 1, SOME (a, r))
                        | SOME (_, br) =>
                            if r > br then findWeakestDeprot (a + 1, SOME (a, r))
                            else findWeakestDeprot (a + 1, bestOpt)
                    end
              in
                case (findBestProt (0, NONE), findWeakestDeprot (0, NONE)) of
                  (SOME (pAtom, pRank), SOME (dAtom, dRank)) =>
                    if pRank < dRank andalso pAtom <> dAtom then
                      let
                        val curM = ChemMol.bondCount curMol
                        val atomsArr = Array.tabulate (curN, fn i => ChemMol.atom (curMol, i))
                        val bondsArr = Array.tabulate (curM, fn i => ChemMol.bond (curMol, i))
                        val keepAtom = Array.array (curN, true)
                        val keepBond = Array.array (curM, true)

                        val pAt = Array.sub (atomsArr, pAtom)
                        val dAt = Array.sub (atomsArr, dAtom)

                        val removedH =
                          if #explicitH pAt > 0 then
                            (Array.update (atomsArr, pAtom,
                               setAtomFields (pAt, #formalCharge pAt - 1, #explicitH pAt - 1,
                                 #implicitH pAt, #aromatic pAt, #stereo pAt));
                             true)
                          else if #implicitH pAt > 0 then
                            (Array.update (atomsArr, pAtom,
                               setAtomFields (pAt, #formalCharge pAt - 1, #explicitH pAt,
                                 #implicitH pAt - 1, #aromatic pAt, #stereo pAt));
                             true)
                          else
                            case List.find (fn (nbr, _) =>
                                   let val hat = Array.sub (atomsArr, nbr)
                                   in #atomicNum hat = 1 andalso #formalCharge hat = 0
                                      andalso not (isSome (#isotope hat))
                                   end) (ChemMol.neighbors (curMol, pAtom)) of
                              SOME (hId, bId) =>
                                (Array.update (keepAtom, hId, false);
                                 Array.update (keepBond, bId, false);
                                 Array.update (atomsArr, pAtom,
                                   setAtomFields (pAt, #formalCharge pAt - 1, #explicitH pAt,
                                     #implicitH pAt, #aromatic pAt, #stereo pAt));
                                 true)
                            | NONE => false
                      in
                        if not removedH then curMol
                        else
                          let
                            val dExpH' =
                              if #aromatic dAt andalso #atomicNum dAt = 7 then #explicitH dAt + 1
                              else #explicitH dAt
                            val dImpH' =
                              if #aromatic dAt andalso #atomicNum dAt = 7 then #implicitH dAt
                              else #implicitH dAt + 1
                            val () = Array.update (atomsArr, dAtom,
                              setAtomFields (dAt, #formalCharge dAt + 1, dExpH', dImpH',
                                #aromatic dAt, #stereo dAt))
                            val hasAr = hasAromaticBond curMol
                            val nextRaw = rebuildFromEdits (curMol, atomsArr, bondsArr, keepAtom, keepBond, not hasAr)
                          in
                            case trySanitize nextRaw of
                              SOME nextMol => step (nextMol, itersLeft - 1)
                            | NONE => curMol
                          end
                      end
                    else curMol
                | _ => curMol
              end

          val molSan = ensureSanitized mol0
        in
          step (molSan, n)
        end
    end

  (* ---- 7. standardize ---- *)

  fun standardize (mol : ChemMol.t) : ChemMol.t =
    let
      val m1 = disconnectMetals mol
      val m2 = normalize m1
      val m3 = reionize m2
      val m4 = stripSalts m3
      val m5 = uncharge m4
    in
      ChemPerceive.sanitize ChemPerceive.defaultOptions m5
    end

  (* ---- 8. enumerateTautomers & canonicalTautomer ---- *)

  fun isPrototropicElem (z : int) : bool =
    z = 6 orelse z = 7 orelse z = 8 orelse z = 15 orelse z = 16
    orelse z = 33 orelse z = 34 orelse z = 52

  fun isMiddleElem (z : int, q : int) : bool =
    z = 6 orelse z = 15 orelse (z = 7 andalso (q = 0 orelse q = 1))

  fun isHeteroPrototropic (z : int) : bool =
    z = 7 orelse z = 8 orelse z = 15 orelse z = 16 orelse z = 33 orelse z = 34 orelse z = 52

  fun isAromHetero (z : int) : bool =
    z = 7 orelse z = 8 orelse z = 15 orelse z = 16 orelse z = 33 orelse z = 34

  fun neighborTautomers (mol : ChemMol.t) : ChemMol.t list =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val ri =
        case ChemMol.ringInfo mol of
          SOME r => r
        | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol
      val ringAtomMask = #atomRingMembership ri
      val out = ref ([] : ChemMol.t list)

      (* Mechanism A: Alternating Single-Double 1,3 / 1,5 / 1,7 / 1,9 shifts on Kekule graph *)
      val kekMolOpt =
        if hasAromaticBond mol then
          (SOME (ChemPerceive.kekulize {clearAromaticFlags = true} mol)
           handle ChemError.Error _ => NONE)
        else SOME mol

      val () =
        case kekMolOpt of
          NONE => ()
        | SOME kmol =>
            let
              val kn = ChemMol.atomCount kmol
              val km = ChemMol.bondCount kmol

              fun hasMultipleBond (a : int) : bool =
                List.exists (fn (_, b) =>
                  let val ord = #order (ChemMol.bond (kmol, b))
                  in ord = ChemMol.Double orelse ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
                  end) (ChemMol.neighbors (kmol, a))

              fun hasTripleBond (a : int) : bool =
                List.exists (fn (_, b) =>
                  let val ord = #order (ChemMol.bond (kmol, b))
                  in ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
                  end) (ChemMol.neighbors (kmol, a))

              fun applyShift (pathAtoms : int list, pathBonds : int list) : unit =
                let
                  val d = hd pathAtoms
                  val a = List.last pathAtoms
                  val atomsArr = Array.tabulate (kn, fn i => ChemMol.atom (kmol, i))
                  val bondsArr = Array.tabulate (km, fn i => ChemMol.bond (kmol, i))
                  val keepAtom = Array.array (kn, true)
                  val keepBond = Array.array (km, true)

                  val dAt = Array.sub (atomsArr, d)
                  val aAt = Array.sub (atomsArr, a)
                  val dNewExpH = if #explicitH dAt > 0 then #explicitH dAt - 1 else 0
                  val () = Array.update (atomsArr, d,
                    setAtomFields (dAt, #formalCharge dAt, dNewExpH, 0, false, ChemMol.AtomStereoNone))

                  val aDeg = ChemMol.degree (kmol, a)
                  val aInRing = Vector.sub (ringAtomMask, a)
                  val az = #atomicNum aAt
                  val aNewExpH =
                    if aInRing andalso aDeg = 2 andalso (az = 7 orelse az = 15 orelse az = 33)
                       andalso #formalCharge aAt = 0
                    then #explicitH aAt + 1
                    else #explicitH aAt
                  val () = Array.update (atomsArr, a,
                    setAtomFields (aAt, #formalCharge aAt, aNewExpH, 0, false, ChemMol.AtomStereoNone))

                  (* Clear implicitH/aromatic on remaining atoms while preserving explicitH (e.g. other [nH]) *)
                  fun clearOther i =
                    if i >= kn then ()
                    else
                      (if i <> d andalso i <> a then
                         let val at = Array.sub (atomsArr, i)
                         in
                           Array.update (atomsArr, i,
                             setAtomFields (at, #formalCharge at, #explicitH at, 0, false, #stereo at))
                         end
                       else ();
                       clearOther (i + 1))
                  val () = clearOther 0

                  fun flipBonds ([], _) = ()
                    | flipBonds (b :: bs, expectSingle) =
                        let
                          val bd = Array.sub (bondsArr, b)
                          val ord' = if expectSingle then ChemMol.Double else ChemMol.Single
                        in
                          Array.update (bondsArr, b, {
                            src = #src bd,
                            dst = #dst bd,
                            order = ord',
                            aromatic = false,
                            conjugated = false,
                            stereo = ChemMol.BondStereoNone,
                            cip = NONE,
                            dir = ChemMol.DirNone,
                            stereoAtoms = NONE
                          });
                          flipBonds (bs, not expectSingle)
                        end
                  val () = flipBonds (pathBonds, true)

                  val candRaw = rebuildFromEdits (kmol, atomsArr, bondsArr, keepAtom, keepBond, true)
                in
                  case trySanitize candRaw of
                    SOME validMol => out := validMol :: !out
                  | NONE => ()
                end

              (* DFS from donor d along alternating Single, Double, Single, ... up to 9 atoms (8 bonds) *)
              fun searchFromDonor (d : int) : unit =
                let
                  val dZ = #atomicNum (ChemMol.atom (kmol, d))
                  val inPath = Array.array (kn, false)
                  val () = Array.update (inPath, d, true)

                  fun dfs (cur : int, stepIdx : int, revAtoms : int list, revBonds : int list) : unit =
                    let
                      val wantSingle = (stepIdx mod 2 = 0)
                      val wantOrder = if wantSingle then ChemMol.Single else ChemMol.Double
                    in
                      List.app (fn (nxt, b) =>
                        if Array.sub (inPath, nxt) then ()
                        else if #order (ChemMol.bond (kmol, b)) <> wantOrder then ()
                        else
                          let
                            val nAt = ChemMol.atom (kmol, nxt)
                            val nZ = #atomicNum nAt
                            val nQ = #formalCharge nAt
                          in
                            if not wantSingle then
                              (* Even step (stepIdx = 1, 3, 5, 7): nxt is a candidate acceptor A! *)
                              (if isPrototropicElem nZ andalso nQ = 0
                                  andalso (dZ <> 6 orelse nZ <> 6)
                               then
                                 applyShift (List.rev (nxt :: revAtoms), List.rev (b :: revBonds))
                               else ();
                               (* Also continue if stepIdx < 7 and nxt can act as middle M *)
                               if stepIdx < 7 andalso isMiddleElem (nZ, nQ) andalso not (hasTripleBond nxt) then
                                 (Array.update (inPath, nxt, true);
                                  dfs (nxt, stepIdx + 1, nxt :: revAtoms, b :: revBonds);
                                  Array.update (inPath, nxt, false))
                               else ())
                            else
                              (* Odd step (stepIdx = 0, 2, 4, 6): nxt is middle M *)
                              if isMiddleElem (nZ, nQ) andalso not (hasTripleBond nxt) then
                                (Array.update (inPath, nxt, true);
                                 dfs (nxt, stepIdx + 1, nxt :: revAtoms, b :: revBonds);
                                 Array.update (inPath, nxt, false))
                              else ()
                          end) (ChemMol.neighbors (kmol, cur))
                    end
                in
                  dfs (d, 0, [d], [])
                end

              fun scanDonors d =
                if d >= kn then ()
                else
                  let
                    val at = ChemMol.atom (kmol, d)
                    val z = #atomicNum at
                    val q = #formalCharge at
                  in
                    if isPrototropicElem z andalso q = 0
                       andalso (#explicitH at + #implicitH at) >= 1
                       andalso not (hasMultipleBond d)
                    then searchFromDonor d
                    else ();
                    scanDonors (d + 1)
                  end
            in
              scanDonors 0
            end

      (* Mechanism B: Direct aromatic ring heteroatom-to-heteroatom H-shift *)
      val () =
        if not (hasAromaticBond mol) then ()
        else
          let
            fun tryAromHop (d : int, a : int) : unit =
              let
                val atomsArr = Array.tabulate (n, fn i => ChemMol.atom (mol, i))
                val bondsArr = Array.tabulate (m, fn i => ChemMol.bond (mol, i))
                val keepAtom = Array.array (n, true)
                val keepBond = Array.array (m, true)
                val dAt = Array.sub (atomsArr, d)
                val aAt = Array.sub (atomsArr, a)
                val () = Array.update (atomsArr, d,
                  setAtomFields (dAt, #formalCharge dAt, 0, 0, #aromatic dAt, #stereo dAt))
                val az = #atomicNum aAt
                val aExpH = if az = 7 orelse az = 15 orelse az = 33 then 1 else 0
                val () = Array.update (atomsArr, a,
                  setAtomFields (aAt, #formalCharge aAt, aExpH, 0, #aromatic aAt, #stereo aAt))
                val candRaw = rebuildFromEdits (mol, atomsArr, bondsArr, keepAtom, keepBond, false)
              in
                case trySanitize candRaw of
                  SOME validMol => out := validMol :: !out
                | NONE => ()
              end

            fun scanAromPairs d =
              if d >= n then ()
              else
                let val dat = ChemMol.atom (mol, d)
                in
                  if #aromatic dat andalso isAromHetero (#atomicNum dat)
                     andalso #formalCharge dat = 0
                     andalso (#explicitH dat + #implicitH dat) >= 1
                  then
                    let
                      (* BFS over aromatic bonds to find reachable aromatic heteroatom acceptors *)
                      val vis = Array.array (n, false)
                      val q = DynArray.new (16, 0)
                      val () = Array.update (vis, d, true)
                      val () = DynArray.push (q, d)
                      fun bfs h =
                        if h >= DynArray.length q then ()
                        else
                          let val u = DynArray.sub (q, h)
                          in
                            List.app (fn (v, b) =>
                              if not (Array.sub (vis, v))
                                 andalso #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic
                              then
                                let val vat = ChemMol.atom (mol, v)
                                in
                                  Array.update (vis, v, true);
                                  DynArray.push (q, v);
                                  if isAromHetero (#atomicNum vat)
                                     andalso #formalCharge vat = 0
                                     andalso ChemMol.totalHydrogens (mol, v) = 0
                                     andalso ChemMol.degree (mol, v) = 2
                                  then tryAromHop (d, v)
                                  else ()
                                end
                              else ()) (ChemMol.neighbors (mol, u));
                            bfs (h + 1)
                          end
                    in
                      bfs 0
                    end
                  else ();
                  scanAromPairs (d + 1)
                end
          in
            scanAromPairs 0
          end
    in
      List.rev (!out)
    end

  fun enumerateTautomers {maxTautomers : int} (mol0 : ChemMol.t) : ChemMol.t list =
    let
      val () =
        if maxTautomers < 1 then
          ChemError.fail (ChemError.Format, "TAUT-MAX",
            "maxTautomers must be >= 1")
        else ()
    in
      if ChemMol.atomCount mol0 = 0 then [ChemMol.empty]
      else
        let
          val molSan = ensureSanitized mol0
          val molStart = ChemMol.removeHydrogens
            {keepChiral = false, keepIsotopes = true, keepMapped = true} molSan
          val molStartSan = ensureSanitized molStart

          fun canonKey m = canonicalGraphKey m

          val k0 = canonKey molStartSan
          val seenRef = ref (StringMap.insert (StringMap.empty, k0, ()))
          val results = DynArray.new (16, molStartSan)
          val () = DynArray.push (results, molStartSan)

          fun bfs idx =
            if idx >= DynArray.length results orelse DynArray.length results >= maxTautomers then ()
            else
              let
                val cur = DynArray.sub (results, idx)
                val nbrs = neighborTautomers cur
                val keyedNbrs =
                  ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2))
                    (List.map (fn cand => (canonKey cand, cand)) nbrs)
                val () =
                  List.app (fn (ck, cand) =>
                    if DynArray.length results >= maxTautomers then ()
                    else
                      case StringMap.find (!seenRef, ck) of
                        SOME () => ()
                      | NONE =>
                          (seenRef := StringMap.insert (!seenRef, ck, ());
                           DynArray.push (results, cand))) keyedNbrs
              in
                bfs (idx + 1)
              end
          val () = bfs 0
        in
          DynArray.toList results
        end
    end

  fun scoreTautomer (mol : ChemMol.t) : int * string =
    let
      val ri =
        case ChemMol.ringInfo mol of
          SOME r => r
        | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol

      (* 1. Aromatic rings: +250 for all-carbon 6-membered aromatic ring, +100 for other aromatic rings *)
      val aromScore =
        List.foldl (fn ({atoms, bonds}, acc) =>
          let
            val allArom =
              List.all (fn a => #aromatic (ChemMol.atom (mol, a))) atoms
              andalso List.all (fn b =>
                let val bd = ChemMol.bond (mol, b)
                in #aromatic bd orelse #order bd = ChemMol.Aromatic
                end) bonds
          in
            if not allArom then acc
            else if List.length atoms = 6
                    andalso List.all (fn a => #atomicNum (ChemMol.atom (mol, a)) = 6) atoms
            then acc + 250
            else acc + 100
          end) 0 (#sssr ri)

      (* 2. Carbonyl, thiocarbonyl, amide, oxime, methyl, and heteroatom-H preferences *)
      val bondScore =
        let
          fun loopB (b, acc) =
            if b >= m then acc
            else
              let
                val bd = ChemMol.bond (mol, b)
                val u = #src bd
                val v = #dst bd
                val au = ChemMol.atom (mol, u)
                val av = ChemMol.atom (mol, v)
                val zu = #atomicNum au
                val zv = #atomicNum av
                val ord = #order bd
              in
                if ord = ChemMol.Double then
                  if (zu = 6 andalso zv = 8) orelse (zu = 8 andalso zv = 6) then
                    let
                      val cAtom = if zu = 6 then u else v
                      val hasAmideN =
                        List.exists (fn (nbr, nb) =>
                          nb <> b andalso #atomicNum (ChemMol.atom (mol, nbr)) = 7
                          andalso #order (ChemMol.bond (mol, nb)) = ChemMol.Single)
                          (ChemMol.neighbors (mol, cAtom))
                    in
                      loopB (b + 1, acc + (if hasAmideN then 6 else 4))
                    end
                  else if (zu = 6 andalso zv = 16) orelse (zu = 16 andalso zv = 6) then
                    loopB (b + 1, acc + 3)
                  else if (zu = 6 andalso zv = 7) orelse (zu = 7 andalso zv = 6) then
                    let
                      val nAtom = if zu = 7 then u else v
                      val isOxime =
                        List.exists (fn (nbr, nb) =>
                          nb <> b andalso #atomicNum (ChemMol.atom (mol, nbr)) = 8
                          andalso ChemMol.totalHydrogens (mol, nbr) >= 1)
                          (ChemMol.neighbors (mol, nAtom))
                    in
                      loopB (b + 1, acc + (if isOxime then 6 else 1))
                    end
                  else if (zu = 15 andalso zv = 8) orelse (zu = 8 andalso zv = 15) then
                    loopB (b + 1, acc + 2)
                  else if (zu = 7 andalso zv = 8) orelse (zu = 8 andalso zv = 7) then
                    (* Penalize nitroso C-N=O vs oxime C=NOH; ignore nitro [N+]([O-])=O *)
                    let val nAtom = if zu = 7 then u else v
                    in
                      if #formalCharge (ChemMol.atom (mol, nAtom)) = 0 then
                        loopB (b + 1, acc - 2)
                      else loopB (b + 1, acc)
                    end
                  else loopB (b + 1, acc)
                else loopB (b + 1, acc)
              end
        in
          loopB (0, 0)
        end

      val atomScore =
        let
          fun loopA (a, acc) =
            if a >= n then acc
            else
              let
                val at = ChemMol.atom (mol, a)
                val z = #atomicNum at
                val th = ChemMol.totalHydrogens (mol, a)
                val deg = ChemMol.degree (mol, a)
              in
                if z = 6 andalso deg = 1 andalso th = 3 then
                  loopA (a + 1, acc + 1)
                else if (z = 15 orelse z = 16 orelse z = 34 orelse z = 52) andalso th > 0 then
                  loopA (a + 1, acc - th)
                else loopA (a + 1, acc)
              end
        in
          loopA (0, 0)
        end

      val smi = canonicalGraphKey mol
    in
      (aromScore + bondScore + atomScore, smi)
    end

  fun canonicalTautomer (mol : ChemMol.t) : ChemMol.t =
    if ChemMol.atomCount mol = 0 then ChemMol.empty
    else
      let
        val tauts = enumerateTautomers {maxTautomers = 256} mol
        val scored = List.map (fn t => (scoreTautomer t, t)) tauts
        fun pickBest ([], best) = #2 best
          | pickBest ((cur as ((s1, smi1), _)) :: rest, best as ((s2, smi2), _)) =
              if s1 > s2 then pickBest (rest, cur)
              else if s1 = s2 andalso String.compare (smi1, smi2) = LESS then pickBest (rest, cur)
              else pickBest (rest, best)
      in
        pickBest (tl scored, hd scored)
      end

  (* ---- 9. murckoScaffold & murckoGeneric ---- *)

  fun murckoScaffold (mol0 : ChemMol.t) : ChemMol.t =
    let
      val n0 = ChemMol.atomCount mol0
    in
      if n0 = 0 then ChemMol.empty
      else
        let
          val molSan = ensureSanitized mol0
          val molNoH = ChemMol.removeHydrogens
            {keepChiral = false, keepIsotopes = false, keepMapped = false} molSan
          val molKek =
            if hasAromaticBond molNoH then
              (ChemPerceive.kekulize {clearAromaticFlags = true} molNoH
               handle ChemError.Error _ => molNoH)
            else molNoH
          val molPrep = ensureSanitized molKek
          val n = ChemMol.atomCount molPrep
          val m = ChemMol.bondCount molPrep
          val ri =
            case ChemMol.ringInfo molPrep of
              SOME r => r
            | NONE => ChemPerceive.perceiveRings ChemLimits.defaults molPrep
          val inRing = #atomRingMembership ri

          val keepAtom = Array.array (n, true)
          val degArr = Array.tabulate (n, fn a => ChemMol.degree (molPrep, a))

          (* Iteratively prune non-ring degree <= 1 atoms (excluding explicit H if any remained) *)
          val q = DynArray.new (16, 0)
          fun seedLeaves a =
            if a >= n then ()
            else
              (if not (Vector.sub (inRing, a)) andalso Array.sub (degArr, a) <= 1 then
                 DynArray.push (q, a)
               else ();
               seedLeaves (a + 1))
          val () = seedLeaves 0

          fun pruneLoop head =
            if head >= DynArray.length q then ()
            else
              let val u = DynArray.sub (q, head)
              in
                if Array.sub (keepAtom, u) andalso not (Vector.sub (inRing, u))
                   andalso Array.sub (degArr, u) <= 1
                then
                  (Array.update (keepAtom, u, false);
                   List.app (fn (v, _) =>
                     if Array.sub (keepAtom, v) then
                       let val dv = Array.sub (degArr, v) - 1
                       in
                         Array.update (degArr, v, dv);
                         if dv <= 1 andalso not (Vector.sub (inRing, v)) then
                           DynArray.push (q, v)
                         else ()
                       end
                     else ()) (ChemMol.neighbors (molPrep, u)))
                else ();
                pruneLoop (head + 1)
              end
          val () = pruneLoop 0

          (* Keep exocyclic =O, =S, =N directly attached to the ring/linker core *)
          val coreMask = Array.vector keepAtom
          fun restoreExocyclic a =
            if a >= n then ()
            else
              (if not (Vector.sub (coreMask, a)) then
                 let
                   val at = ChemMol.atom (molPrep, a)
                   val z = #atomicNum at
                   val nbrs = ChemMol.neighbors (molPrep, a)
                 in
                   if (z = 8 orelse z = 16 orelse z = 7)
                      andalso #formalCharge at = 0
                      andalso List.length nbrs = 1
                   then
                     let
                       val (v, b) = hd nbrs
                       val bd = ChemMol.bond (molPrep, b)
                     in
                       if Vector.sub (coreMask, v) andalso #order bd = ChemMol.Double then
                         Array.update (keepAtom, a, true)
                       else ()
                     end
                   else ()
                 end
               else ();
               restoreExocyclic (a + 1))
          val () = restoreExocyclic 0

          val hasAny =
            let
              fun anyK a =
                if a >= n then false
                else if Array.sub (keepAtom, a) then true
                else anyK (a + 1)
            in
              anyK 0
            end
        in
          if not hasAny then ChemMol.empty
          else
            let
              val atomsArr = Array.tabulate (n, fn a =>
                let
                  val at = ChemMol.atom (molPrep, a)
                  val z = #atomicNum at
                  val keptNbrs = List.filter (fn (v, _) => Array.sub (keepAtom, v))
                    (ChemMol.neighbors (molPrep, a))
                  val keptDeg = List.length keptNbrs
                  val hasKeptMult = List.exists (fn (_, b) =>
                    let val ord = #order (ChemMol.bond (molPrep, b))
                    in ord = ChemMol.Double orelse ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
                    end) keptNbrs
                  val expH' =
                    if Array.sub (keepAtom, a) andalso Vector.sub (inRing, a)
                       andalso (z = 7 orelse z = 15 orelse z = 33)
                       andalso #formalCharge at = 0
                       andalso keptDeg = 2 andalso not hasKeptMult
                    then Int.max (1, #explicitH at)
                    else #explicitH at
                in
                  setAtomFields (at, #formalCharge at, expH', 0, false, #stereo at)
                end)
              val bondsArr = Array.tabulate (m, fn b => ChemMol.bond (molPrep, b))
              val keepBond = Array.tabulate (m, fn b =>
                let val bd = Array.sub (bondsArr, b)
                in Array.sub (keepAtom, #src bd) andalso Array.sub (keepAtom, #dst bd)
                end)
              val rebuilt = rebuildFromEdits (molPrep, atomsArr, bondsArr, keepAtom, keepBond, true)
            in
              ChemPerceive.sanitize ChemPerceive.defaultOptions rebuilt
            end
        end
    end

  fun murckoGeneric (mol : ChemMol.t) : ChemMol.t =
    let
      val scaf = murckoScaffold mol
      val n = ChemMol.atomCount scaf
    in
      if n = 0 then ChemMol.empty
      else
        let
          val m = ChemMol.bondCount scaf
          val atomsArr = Array.tabulate (n, fn _ =>
            {
              atomicNum = 6,
              formalCharge = 0,
              isotope = NONE,
              explicitH = 0,
              implicitH = 0,
              radicals = 0,
              aromatic = false,
              hybridization = ChemMol.HybUnspecified,
              stereo = ChemMol.AtomStereoNone,
              cip = NONE,
              atomMap = NONE,
              props = []
            })
          val bondsArr = Array.tabulate (m, fn b =>
            let val bd = ChemMol.bond (scaf, b)
            in
              {
                src = #src bd,
                dst = #dst bd,
                order = ChemMol.Single,
                aromatic = false,
                conjugated = false,
                stereo = ChemMol.BondStereoNone,
                cip = NONE,
                dir = ChemMol.DirNone,
                stereoAtoms = NONE
              }
            end)
          val keepAtom = Array.array (n, true)
          val keepBond = Array.array (m, true)
          val rebuilt = rebuildFromEdits (scaf, atomsArr, bondsArr, keepAtom, keepBond, true)
        in
          ChemPerceive.sanitize ChemPerceive.defaultOptions rebuilt
        end
    end

  (* ---- 10. Fragmentation helper (shared by BRICS and RECAP) ---- *)

  fun cleaveBondsWithDummies (mol : ChemMol.t,
                              cuts : (ChemMol.bond_id * int option * int option) list)
      : ChemMol.t list =
    if ChemMol.atomCount mol = 0 then []
    else if List.null cuts then [ensureSanitized mol]
    else
      let
        val n = ChemMol.atomCount mol
        val m = ChemMol.bondCount mol
        val cutMap = List.foldl (fn ((b, iu, iv), mp) => IntMap.insert (mp, b, (iu, iv)))
          IntMap.empty cuts

        val bld = ChemMol.Builder.new ()
        val () = ChemMol.Builder.setSanitizeState (bld, ChemMol.Unsanitized)

        fun copyAtoms a =
          if a >= n then ()
          else
            let val at = ChemMol.atom (mol, a)
            in
              ignore (ChemMol.Builder.addAtom (bld,
                setAtomFields (at, #formalCharge at, #explicitH at, 0, #aromatic at, #stereo at)));
              copyAtoms (a + 1)
            end
        val () = copyAtoms 0

        fun makeDummyAtom (isoOpt : int option) : ChemMol.atom =
          {
            atomicNum = 0,
            formalCharge = 0,
            isotope = isoOpt,
            explicitH = 0,
            implicitH = 0,
            radicals = 0,
            aromatic = false,
            hybridization = ChemMol.HybUnspecified,
            stereo = ChemMol.AtomStereoNone,
            cip = NONE,
            atomMap = NONE,
            props = []
          }

        fun makeDummyBond (src : int, dst : int, ord : ChemMol.bond_order) : ChemMol.bond =
          {
            src = src,
            dst = dst,
            order = ord,
            aromatic = false,
            conjugated = false,
            stereo = ChemMol.BondStereoNone,
            cip = NONE,
            dir = ChemMol.DirNone,
            stereoAtoms = NONE
          }

        fun processBonds b =
          if b >= m then ()
          else
            let val bd = ChemMol.bond (mol, b)
            in
              (case IntMap.find (cutMap, b) of
                 NONE => ignore (ChemMol.Builder.addBond (bld, bd))
               | SOME (isoU, isoV) =>
                   let
                     val du = ChemMol.Builder.addAtom (bld, makeDummyAtom isoU)
                     val dv = ChemMol.Builder.addAtom (bld, makeDummyAtom isoV)
                     val cutOrd =
                       case #order bd of
                         ChemMol.Double => ChemMol.Double
                       | _ => ChemMol.Single
                   in
                     ignore (ChemMol.Builder.addBond (bld, makeDummyBond (#src bd, du, cutOrd)));
                     ignore (ChemMol.Builder.addBond (bld, makeDummyBond (#dst bd, dv, cutOrd)))
                   end);
              processBonds (b + 1)
            end
        val () = processBonds 0

        val fragMol = ChemMol.Builder.freeze bld
        val frags = ChemMol.splitFragments fragMol
        val dedup =
          List.foldl (fn (f, mp) =>
            let
              val fSan = ChemPerceive.sanitize ChemPerceive.defaultOptions f
              val k = canonicalGraphKey fSan
            in
              case StringMap.find (mp, k) of
                SOME _ => mp
              | NONE => StringMap.insert (mp, k, fSan)
            end) StringMap.empty frags
      in
        List.map #2 (StringMap.toList dedup)
      end

  (* ---- 11. bricsDecompose (Degen et al. 2008, 16 chemical environments) ---- *)

  fun heavyNeighbors (mol : ChemMol.t, a : ChemMol.atom_id) : (ChemMol.atom_id * ChemMol.bond_id) list =
    List.filter (fn (nbr, _) => #atomicNum (ChemMol.atom (mol, nbr)) <> 1)
      (ChemMol.neighbors (mol, a))

  fun isCarbonylC (mol : ChemMol.t, a : ChemMol.atom_id) : bool =
    let val at = ChemMol.atom (mol, a)
    in
      #atomicNum at = 6 andalso not (#aromatic at)
      andalso List.exists (fn (nbr, b) =>
        #atomicNum (ChemMol.atom (mol, nbr)) = 8
        andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double
        andalso List.length (heavyNeighbors (mol, nbr)) = 1)
        (heavyNeighbors (mol, a))
    end

  fun isSulfonylS (mol : ChemMol.t, a : ChemMol.atom_id) : bool =
    let val at = ChemMol.atom (mol, a)
    in
      #atomicNum at = 16 andalso not (#aromatic at)
      andalso
      let
        val oxDbls = List.filter (fn (nbr, b) =>
          #atomicNum (ChemMol.atom (mol, nbr)) = 8
          andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double
          andalso List.length (heavyNeighbors (mol, nbr)) = 1)
          (heavyNeighbors (mol, a))
      in
        List.length oxDbls = 2
      end
    end

  (* Returns the candidate BRICS environment IDs (1..16) applicable to atom a *)
  fun bricsAtomEnvs (mol : ChemMol.t, inRing : bool vector, a : ChemMol.atom_id) : int list =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val q = #formalCharge at
      val arom = #aromatic at
      val ringA = Vector.sub (inRing, a)
      val hNbrs = heavyNeighbors (mol, a)
      val hDeg = List.length hNbrs
      val hasMultiple =
        List.exists (fn (_, b) =>
          let val ord = #order (ChemMol.bond (mol, b))
          in ord = ChemMol.Double orelse ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
          end) hNbrs
      val hasDoubleC =
        List.exists (fn (nbr, b) =>
          #atomicNum (ChemMol.atom (mol, nbr)) = 6
          andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double) hNbrs
      val adjHet =
        List.exists (fn (nbr, _) =>
          let val nz = #atomicNum (ChemMol.atom (mol, nbr))
          in nz = 7 orelse nz = 8 orelse nz = 16
          end) hNbrs
      val adjCarbonyl =
        List.exists (fn (nbr, _) => isCarbonylC (mol, nbr)) hNbrs
      val adjSulfonyl =
        List.exists (fn (nbr, _) => isSulfonylS (mol, nbr)) hNbrs
    in
      if q <> 0 orelse hDeg <= 1 then []
      else if ringA then
        if arom then
          if z = 6 then
            let
              val adjAromHet = List.exists (fn (nbr, b) =>
                let
                  val nat = ChemMol.atom (mol, nbr)
                  val nz = #atomicNum nat
                in
                  (#order (ChemMol.bond (mol, b)) = ChemMol.Aromatic orelse #aromatic nat)
                  andalso (nz = 7 orelse nz = 8 orelse nz = 16)
                end) hNbrs
            in
              if adjAromHet then [14] else [16]
            end
          else if z = 7 then [9]
          else []
        else
          if z = 6 then
            let
              val adjRingHet = List.exists (fn (nbr, _) =>
                Vector.sub (inRing, nbr) andalso
                let val nz = #atomicNum (ChemMol.atom (mol, nbr))
                in nz = 7 orelse nz = 8 orelse nz = 16
                end) hNbrs
            in
              if adjRingHet then [13] else [15]
            end
          else if z = 7 andalso adjCarbonyl then [10]
          else []
      else
        (* Non-ring atom environments *)
        if z = 6 then
          if isCarbonylC (mol, a) andalso hDeg = 3 then
            let
              val adjRing = List.exists (fn (nbr, _) => Vector.sub (inRing, nbr)) hNbrs
              val adjNO = List.exists (fn (nbr, b) =>
                #order (ChemMol.bond (mol, b)) = ChemMol.Single andalso
                let val nz = #atomicNum (ChemMol.atom (mol, nbr))
                in nz = 7 orelse nz = 8
                end) hNbrs
              val l1 = if adjNO then [1] else []
              val l6 = if adjRing then [6] else []
            in
              l1 @ l6
            end
          else if hasDoubleC andalso not (isCarbonylC (mol, a)) then [7]
          else if not hasMultiple then
            let
              val l4 = if adjHet then [4] else []
              val l8 = [8]
            in
              l4 @ l8
            end
          else []
        else if z = 8 andalso not hasMultiple andalso hDeg = 2 then [3]
        else if z = 7 andalso not hasMultiple then
          if adjSulfonyl then [2, 5] else [5]
        else if z = 16 then
          if isSulfonylS (mol, a) andalso hDeg >= 3 then [12]
          else if not hasMultiple andalso hDeg = 2 then [11]
          else []
        else []
    end

  fun bricsPairAllowed (e1 : int, e2 : int) : bool =
    let
      val (a, b) = if e1 <= e2 then (e1, e2) else (e2, e1)
    in
      case (a, b) of
        (1, 2) => true | (1, 3) => true | (1, 5) => true | (1, 10) => true
      | (2, 12) => true
      | (3, 4) => true | (3, 13) => true | (3, 14) => true | (3, 15) => true | (3, 16) => true
      | (4, 5) => true | (4, 11) => true
      | (5, 12) => true | (5, 13) => true | (5, 14) => true | (5, 15) => true | (5, 16) => true
      | (6, 13) => true | (6, 14) => true | (6, 15) => true | (6, 16) => true
      | (7, 7) => true
      | (8, 9) => true | (8, 10) => true | (8, 13) => true | (8, 14) => true | (8, 15) => true | (8, 16) => true
      | (9, 13) => true | (9, 14) => true | (9, 15) => true | (9, 16) => true
      | (10, 13) => true | (10, 14) => true | (10, 15) => true | (10, 16) => true
      | (11, 13) => true | (11, 14) => true | (11, 15) => true | (11, 16) => true
      | (12, 13) => true | (12, 14) => true | (12, 15) => true | (12, 16) => true
      | (13, 14) => true | (13, 15) => true | (13, 16) => true
      | (14, 14) => true | (14, 15) => true | (14, 16) => true
      | (15, 15) => true | (15, 16) => true
      | (16, 16) => true
      | _ => false
    end

  fun findBricsPair (e1s : int list, e2s : int list, ord : ChemMol.bond_order) : (int * int) option =
    let
      fun findFirst [] = NONE
        | findFirst (e1 :: rest1) =
            let
              fun findSecond [] = findFirst rest1
                | findSecond (e2 :: rest2) =
                    let
                      val okOrder =
                        if ord = ChemMol.Double then (e1 = 7 andalso e2 = 7)
                        else if ord = ChemMol.Single then not (e1 = 7 andalso e2 = 7)
                        else false
                    in
                      if okOrder andalso bricsPairAllowed (e1, e2) then SOME (e1, e2)
                      else findSecond rest2
                    end
            in
              findSecond e2s
            end
    in
      findFirst e1s
    end

  fun bricsFragments (mol0 : ChemMol.t) : ChemMol.t list =
    if ChemMol.atomCount mol0 = 0 then []
    else
      let
        val mol = ensureSanitized mol0
        val ri =
          case ChemMol.ringInfo mol of
            SOME r => r
          | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol
        val atomInRing = #atomRingMembership ri
        val bondInRing = #bondRingMembership ri
        val n = ChemMol.atomCount mol
        val m = ChemMol.bondCount mol
        val envVec = Vector.tabulate (n, fn a => bricsAtomEnvs (mol, atomInRing, a))

        fun collectCuts (b, acc) =
          if b >= m then List.rev acc
          else if Vector.sub (bondInRing, b) then collectCuts (b + 1, acc)
          else
            let
              val bd = ChemMol.bond (mol, b)
              val u = #src bd
              val v = #dst bd
              val ord = #order bd
            in
              if ord <> ChemMol.Single andalso ord <> ChemMol.Double then
                collectCuts (b + 1, acc)
              else
                case findBricsPair (Vector.sub (envVec, u), Vector.sub (envVec, v), ord) of
                  NONE => collectCuts (b + 1, acc)
                | SOME (eu, ev) =>
                    collectCuts (b + 1, (b, SOME eu, SOME ev) :: acc)
            end
        val cuts = collectCuts (0, [])
      in
        cleaveBondsWithDummies (mol, cuts)
      end

  fun bricsDecomposeWith (fmt : ChemMol.t -> string) (mol0 : ChemMol.t) : string list =
    let
      val frags = bricsFragments mol0
      val mp = List.foldl (fn (f, acc) => StringMap.insert (acc, fmt f, ())) StringMap.empty frags
    in
      ListSort.sort String.compare (StringMap.keys mp)
    end

  (* ---- 12. recapDecompose (Lewell et al. 1998, 11 bond-cleavage rules) ---- *)

  fun isRecapBond (mol : ChemMol.t, atomInRing : bool vector,
                   u : int, v : int, ord : ChemMol.bond_order) : bool =
    let
      val au = ChemMol.atom (mol, u)
      val av = ChemMol.atom (mol, v)
      val zu = #atomicNum au
      val zv = #atomicNum av
      val qu = #formalCharge au
      val qv = #formalCharge av
      val du = List.length (heavyNeighbors (mol, u))
      val dv = List.length (heavyNeighbors (mol, v))
      val ru = Vector.sub (atomInRing, u)
      val rv = Vector.sub (atomInRing, v)
      fun hasMult a = List.exists (fn (_, b) =>
        let val bo = #order (ChemMol.bond (mol, b))
        in bo = ChemMol.Double orelse bo = ChemMol.Triple orelse bo = ChemMol.Quadruple
        end) (heavyNeighbors (mol, a))
      fun isSp3C (a, at, d) =
        #atomicNum at = 6 andalso #formalCharge at = 0 andalso not (#aromatic at)
        andalso not (hasMult a) andalso d >= 2
      fun isAmineN (a, at, d) =
        #atomicNum at = 7 andalso #formalCharge at = 0 andalso not (#aromatic at)
        andalso not (hasMult a) andalso d >= 2
      fun checkDir (x, ax, dx, rx, y, ay, dy, ry) =
        if ord = ChemMol.Double then
          (* Rule 6: acyclic olefin C=C *)
          #atomicNum ax = 6 andalso #atomicNum ay = 6
          andalso not rx andalso not ry andalso dx >= 2 andalso dy >= 2
        else if ord <> ChemMol.Single then false
        else if dx <= 1 orelse dy <= 1 then false
        else
          (* Rule 1 & 4: amide / urea C(=O)-N *)
          (isCarbonylC (mol, x) andalso #atomicNum ay = 7 andalso not (#aromatic ay))
          (* Rule 2: ester C(=O)-O *)
          orelse (isCarbonylC (mol, x) andalso #atomicNum ay = 8 andalso not (#aromatic ay))
          (* Rule 3: amine N-C(sp3) *)
          orelse (isAmineN (x, ax, dx) andalso not rx
                  andalso not (List.exists (fn (nb, _) => isCarbonylC (mol, nb) orelse isSulfonylS (mol, nb))
                                 (heavyNeighbors (mol, x)))
                  andalso isSp3C (y, ay, dy))
          (* Rule 5: ether O-C *)
          orelse (#atomicNum ax = 8 andalso #formalCharge ax = 0 andalso not (#aromatic ax)
                  andalso not rx andalso not (isCarbonylC (mol, y)) andalso not (isSulfonylS (mol, y))
                  andalso #atomicNum ay = 6)
          (* Rule 7: quaternary [N+]-C *)
          orelse (#atomicNum ax = 7 andalso #formalCharge ax = 1 andalso dx = 4
                  andalso #atomicNum ay = 6)
          (* Rule 8: aromatic n-C(sp3) *)
          orelse (#atomicNum ax = 7 andalso #aromatic ax andalso isSp3C (y, ay, dy))
          (* Rule 9: lactam ring N-C *)
          orelse (#atomicNum ax = 7 andalso rx andalso not (#aromatic ax)
                  andalso List.exists (fn (nb, _) => isCarbonylC (mol, nb)) (heavyNeighbors (mol, x))
                  andalso #atomicNum ay = 6 andalso not ry)
          (* Rule 10: biaryl c-c *)
          orelse (#atomicNum ax = 6 andalso #aromatic ax
                  andalso #atomicNum ay = 6 andalso #aromatic ay)
          (* Rule 11: sulfonamide S(=O)(=O)-N *)
          orelse (isSulfonylS (mol, x) andalso #atomicNum ay = 7 andalso not (#aromatic ay))
    in
      ignore (zu, zv, qu, qv);
      checkDir (u, au, du, ru, v, av, dv, rv)
      orelse checkDir (v, av, dv, rv, u, au, du, ru)
    end

  fun recapFragments (mol0 : ChemMol.t) : ChemMol.t list =
    if ChemMol.atomCount mol0 = 0 then []
    else
      let
        val mol = ensureSanitized mol0
        val ri =
          case ChemMol.ringInfo mol of
            SOME r => r
          | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol
        val atomInRing = #atomRingMembership ri
        val bondInRing = #bondRingMembership ri
        val m = ChemMol.bondCount mol

        fun collectCuts (b, acc) =
          if b >= m then List.rev acc
          else if Vector.sub (bondInRing, b) then collectCuts (b + 1, acc)
          else
            let val bd = ChemMol.bond (mol, b)
            in
              if isRecapBond (mol, atomInRing, #src bd, #dst bd, #order bd) then
                collectCuts (b + 1, (b, NONE, NONE) :: acc)
              else collectCuts (b + 1, acc)
            end
        val cuts = collectCuts (0, [])
      in
        cleaveBondsWithDummies (mol, cuts)
      end

  fun recapDecomposeWith (fmt : ChemMol.t -> string) (mol0 : ChemMol.t) : string list =
    let
      val frags = recapFragments mol0
      val mp = List.foldl (fn (f, acc) => StringMap.insert (acc, fmt f, ())) StringMap.empty frags
    in
      ListSort.sort String.compare (StringMap.keys mp)
    end
end
