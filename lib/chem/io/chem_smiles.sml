(* OpenSMILES, CXSMILES, canonical isomeric SMILES, and SELFIES parsers and writers.

   Implements: CHEM_SMILES *)
structure ChemSmiles :> CHEM_SMILES =
struct
  (* ---- Character & small helpers ---- *)

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"
  fun isUpper (c : char) : bool = c >= #"A" andalso c <= #"Z"
  fun isLower (c : char) : bool = c >= #"a" andalso c <= #"z"
  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun checkInputLimit (lim : ChemLimits.limits, s : string) : unit =
    (ChemLimits.validate lim;
     if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
       ChemError.fail (ChemError.LimitExceeded, "SMI-INPUT-BYTES",
         "SMILES input exceeds maxInputBytes")
     else ())

  fun makeAtom (z : int, q : int, iso : int option, expH : int, rad : int,
                arom : bool, stereo : ChemMol.atom_stereo, amap : int option,
                props : (string * string) list) : ChemMol.atom =
    {
      atomicNum = z,
      formalCharge = q,
      isotope = iso,
      explicitH = expH,
      implicitH = 0,
      radicals = rad,
      aromatic = arom,
      hybridization = ChemMol.HybUnspecified,
      stereo = stereo,
      cip = NONE,
      atomMap = amap,
      props = props
    }

  fun makeBond (src : int, dst : int, ord : ChemMol.bond_order, arom : bool,
                dir : ChemMol.bond_dir) : ChemMol.bond =
    {
      src = src,
      dst = dst,
      order = ord,
      aromatic = arom,
      conjugated = arom,
      stereo = ChemMol.BondStereoNone,
      cip = NONE,
      dir = dir,
      stereoAtoms = NONE
    }

  fun flipDir (ChemMol.DirUp) = ChemMol.DirDown
    | flipDir (ChemMol.DirDown) = ChemMol.DirUp
    | flipDir d = d

  fun parityIsOdd (xs : int list, ys : int list) : bool =
    let
      val n = List.length xs
    in
      if n <> List.length ys then false
      else
        let
          val xArr = Array.fromList xs
          val yArr = Array.fromList ys
          val pos = Array.array (n, 0)
          fun mapI i =
            if i >= n then true
            else
              let
                val v = Array.sub (xArr, i)
                fun findJ j =
                  if j >= n then ~1
                  else if Array.sub (yArr, j) = v then j
                  else findJ (j + 1)
                val j = findJ 0
              in
                if j < 0 then false
                else (Array.update (pos, i, j); mapI (i + 1))
              end
        in
          if not (mapI 0) then false
          else
            let
              val inv = ref 0
              fun loopI i =
                if i >= n then ()
                else
                  let
                    val pi = Array.sub (pos, i)
                    fun loopJ j =
                      if j >= n then ()
                      else (if pi > Array.sub (pos, j) then inv := !inv + 1 else ();
                            loopJ (j + 1))
                  in
                    loopJ (i + 1);
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              (!inv mod 2) = 1
            end
        end
    end

  (* ---- Iterative OpenSMILES Parser ---- *)

  type pending_bond = {
    order : ChemMol.bond_order option,
    dir : ChemMol.bond_dir
  }

  val noPendingBond : pending_bond = {order = NONE, dir = ChemMol.DirNone}

  type ring_entry = {
    atom : int,
    slotId : int,
    order : ChemMol.bond_order option,
    dir : ChemMol.bond_dir
  }

  fun parseSmilesCore (lim : ChemLimits.limits, raw0 : string)
      : ChemMol.t * int vector * string =
    let
      val () = checkInputLimit (lim, raw0)
      val raw = stripUtf8Bom raw0
      val len = String.size raw
      fun skipWs i =
        if i < len andalso isSpace (String.sub (raw, i)) then skipWs (i + 1) else i
      val startIdx = skipWs 0
      fun findWs i =
        if i >= len then i
        else if isSpace (String.sub (raw, i)) then i
        else findWs (i + 1)
      val smiEnd = findWs startIdx
      val smi = String.substring (raw, startIdx, smiEnd - startIdx)
      val tail =
        if smiEnd >= len then ""
        else
          let val t0 = skipWs smiEnd
          in String.substring (raw, t0, len - t0)
          end
      val nLen = String.size smi
      val () =
        if nLen = 0 then
          ChemError.fail (ChemError.Syntax, "SMI-EMPTY", "empty SMILES string")
        else ()

      val bld = ChemMol.Builder.new ()
      val maxAtoms = #maxAtoms lim
      val maxBonds = #maxBonds lim
      val maxDepth = #maxSmilesBranchDepth lim

      val atomCountRef = ref 0
      val bondCountRef = ref 0
      val nextSlotId = ref 100

      (* Per-atom SMILES ligand appearance order:
         positive/zero ints = neighbor atom_id, ~1 = bracket explicit H,
         ~100 - k = pending ring slot *)
      val ligOrders : int list DynArray.t = DynArray.new (16, [])
      val slotToNbr : int IntMap.map ref = ref IntMap.empty
      val isBracketAtom : bool DynArray.t = DynArray.new (16, false)
      val origExplicitHSpec : bool DynArray.t = DynArray.new (16, false)

      fun appendLig (a : int, item : int) : unit =
        DynArray.update (ligOrders, a, item :: DynArray.sub (ligOrders, a))

      fun addAtomChecked (at : ChemMol.atom, isBrk : bool, hasHSpec : bool) : int =
        let
          val cnt = !atomCountRef
        in
          if cnt >= maxAtoms then
            ChemError.fail (ChemError.LimitExceeded, "SMI-MAX-ATOMS",
              "SMILES atom count exceeds maxAtoms " ^ Int.toString maxAtoms)
          else
            let
              val id = ChemMol.Builder.addAtom (bld, at)
            in
              atomCountRef := cnt + 1;
              DynArray.push (ligOrders, []);
              DynArray.push (isBracketAtom, isBrk);
              DynArray.push (origExplicitHSpec, hasHSpec);
              id
            end
        end

      fun addBondChecked (bd : ChemMol.bond) : unit =
        let
          val cnt = !bondCountRef
        in
          if cnt >= maxBonds then
            ChemError.fail (ChemError.LimitExceeded, "SMI-MAX-BONDS",
              "SMILES bond count exceeds maxBonds " ^ Int.toString maxBonds)
          else
            (ignore (ChemMol.Builder.addBond (bld, bd));
             bondCountRef := cnt + 1)
        end

      val aromFlags : bool DynArray.t = DynArray.new (16, false)

      fun addAtomWithArom (at : ChemMol.atom, isBrk : bool, hasHSpec : bool) : int =
        let val id = addAtomChecked (at, isBrk, hasHSpec)
        in
          DynArray.push (aromFlags, #aromatic at);
          id
        end

      fun connectAtoms (u : int, v : int, ordOpt : ChemMol.bond_order option,
                        dir : ChemMol.bond_dir, dirFromU : bool) : unit =
        let
          val (ord, isAr) =
            case ordOpt of
              SOME ChemMol.Aromatic => (ChemMol.Aromatic, true)
            | SOME o1 => (o1, false)
            | NONE =>
                if DynArray.sub (aromFlags, u) andalso DynArray.sub (aromFlags, v) then
                  (ChemMol.Aromatic, true)
                else (ChemMol.Single, false)
          val (s, d) = if dirFromU then (u, v) else (v, u)
        in
          addBondChecked (makeBond (s, d, ord, isAr, dir))
        end

      fun parseUint (idx : int, maxDigits : int) : int * int =
        let
          fun loop (i, k, acc) =
            if i < nLen andalso k < maxDigits andalso isDigit (String.sub (smi, i)) then
              let val d = Char.ord (String.sub (smi, i)) - Char.ord #"0"
              in
                if acc > 100000000 then
                  ChemError.fail (ChemError.Syntax, "SMI-INT", "integer overflow in SMILES")
                else loop (i + 1, k + 1, acc * 10 + d)
              end
            else (acc, i)
        in
          loop (idx, 0, 0)
        end

      fun parseBracketAtom (idx : int) : (ChemMol.atom * bool * int) =
        let
          val i0 = idx + 1 (* skip '[' *)
          val () =
            if i0 >= nLen then
              ChemError.fail (ChemError.Syntax, "SMI-BRK-EOF", "unclosed '[' in SMILES")
            else ()
          (* 1. Optional isotope *)
          val (isoOpt, i1) =
            if i0 < nLen andalso isDigit (String.sub (smi, i0)) then
              let val (v, j) = parseUint (i0, 4)
              in
                if v <= 0 then
                  ChemError.fail (ChemError.Syntax, "SMI-ISO", "invalid isotope 0")
                else (SOME v, j)
              end
            else (NONE, i0)

          (* 2. Element symbol *)
          val () =
            if i1 >= nLen then
              ChemError.fail (ChemError.Syntax, "SMI-BRK-ELEM", "missing element in '['")
            else ()
          val c1 = String.sub (smi, i1)
          val (sym, isArom, i2) =
            if c1 = #"*" then ("*", false, i1 + 1)
            else if isUpper c1 then
              if i1 + 1 < nLen andalso isLower (String.sub (smi, i1 + 1)) then
                let
                  val s2 = String.substring (smi, i1, 2)
                in
                  case ChemElement.bySymbol s2 of
                    SOME _ => (s2, false, i1 + 2)
                  | NONE =>
                      (* E.g. [CH3] or [BH4-] -> C + H3 *)
                      (String.str c1, false, i1 + 1)
                end
              else (String.str c1, false, i1 + 1)
            else if isLower c1 then
              if i1 + 1 < nLen andalso isLower (String.sub (smi, i1 + 1)) then
                let val s2 = String.substring (smi, i1, 2)
                in
                  if s2 = "se" orelse s2 = "as" then (s2, true, i1 + 2)
                  else (String.str c1, true, i1 + 1)
                end
              else (String.str c1, true, i1 + 1)
            else
              ChemError.fail (ChemError.Syntax, "SMI-BRK-SYM",
                "invalid atom symbol in SMILES bracket")

          val elem =
            case ChemElement.bySymbol sym of
              SOME e => e
            | NONE =>
                ChemError.fail (ChemError.Syntax, "SMI-ELEM",
                  "unknown element symbol '" ^ sym ^ "'")
          val z = #atomicNum elem
          val () =
            if isArom andalso not (z = 5 orelse z = 6 orelse z = 7 orelse z = 8
                                   orelse z = 15 orelse z = 16 orelse z = 33 orelse z = 34)
            then
              ChemError.fail (ChemError.Aromaticity, "SMI-AROM-ELEM",
                "element '" ^ sym ^ "' cannot be aromatic in OpenSMILES")
            else ()

          (* 3. Optional chirality *)
          val (stereo, i3) =
            if i2 < nLen andalso String.sub (smi, i2) = #"@" then
              if i2 + 1 < nLen andalso String.sub (smi, i2 + 1) = #"@" then
                (ChemMol.TetraCW, i2 + 2)
              else if i2 + 3 < nLen andalso String.substring (smi, i2 + 1, 2) = "TH" then
                let val (n, j) = parseUint (i2 + 3, 2)
                in
                  if n = 1 then (ChemMol.TetraCCW, j)
                  else if n = 2 then (ChemMol.TetraCW, j)
                  else ChemError.fail (ChemError.Stereo, "SMI-TH", "invalid @TH index")
                end
              else if i2 + 3 < nLen andalso String.substring (smi, i2 + 1, 2) = "AL" then
                let val (n, j) = parseUint (i2 + 3, 2)
                in
                  if n = 1 orelse n = 2 then (ChemMol.Allene n, j)
                  else ChemError.fail (ChemError.Stereo, "SMI-AL", "invalid @AL index")
                end
              else if i2 + 3 < nLen andalso String.substring (smi, i2 + 1, 2) = "SP" then
                let val (n, j) = parseUint (i2 + 3, 2)
                in
                  if n >= 1 andalso n <= 3 then (ChemMol.SquarePlanar n, j)
                  else ChemError.fail (ChemError.Stereo, "SMI-SP", "invalid @SP index")
                end
              else if i2 + 3 < nLen andalso String.substring (smi, i2 + 1, 2) = "TB" then
                let val (n, j) = parseUint (i2 + 3, 2)
                in
                  if n >= 1 andalso n <= 20 then (ChemMol.TrigonalBipyramidal n, j)
                  else ChemError.fail (ChemError.Stereo, "SMI-TB", "invalid @TB index")
                end
              else if i2 + 3 < nLen andalso String.substring (smi, i2 + 1, 2) = "OH" then
                let val (n, j) = parseUint (i2 + 3, 2)
                in
                  if n >= 1 andalso n <= 30 then (ChemMol.Octahedral n, j)
                  else ChemError.fail (ChemError.Stereo, "SMI-OH", "invalid @OH index")
                end
              else (ChemMol.TetraCCW, i2 + 1)
            else (ChemMol.AtomStereoNone, i2)

          (* 4. Optional H count *)
          val (expH, hasHSpec, i4) =
            if i3 < nLen andalso String.sub (smi, i3) = #"H" then
              if i3 + 1 < nLen andalso isDigit (String.sub (smi, i3 + 1)) then
                let val (h, j) = parseUint (i3 + 1, 2)
                in (h, true, j)
                end
              else (1, true, i3 + 1)
            else (0, false, i3)

          (* 5. Optional formal charge *)
          val (charge, i5) =
            if i4 < nLen andalso (String.sub (smi, i4) = #"+" orelse String.sub (smi, i4) = #"-") then
              let
                val sign = if String.sub (smi, i4) = #"+" then 1 else ~1
                val sc = String.sub (smi, i4)
              in
                if i4 + 1 < nLen andalso isDigit (String.sub (smi, i4 + 1)) then
                  let val (mag, j) = parseUint (i4 + 1, 2)
                  in (sign * mag, j)
                  end
                else
                  let
                    fun countSign (j, acc) =
                      if j < nLen andalso String.sub (smi, j) = sc andalso acc < 16 then
                        countSign (j + 1, acc + 1)
                      else (sign * acc, j)
                  in
                    countSign (i4, 0)
                  end
              end
            else (0, i4)

          (* 6. Optional atom map :n *)
          val (amapOpt, i6) =
            if i5 < nLen andalso String.sub (smi, i5) = #":" then
              if i5 + 1 < nLen andalso isDigit (String.sub (smi, i5 + 1)) then
                let val (m, j) = parseUint (i5 + 1, 8)
                in (SOME m, j)
                end
              else ChemError.fail (ChemError.Syntax, "SMI-AMAP", "expected digit after ':'")
            else (NONE, i5)

          val () =
            if i6 >= nLen orelse String.sub (smi, i6) <> #"]" then
              ChemError.fail (ChemError.Syntax, "SMI-BRK-CLOSE",
                "expected ']' closing bracket atom at index " ^ Int.toString i6)
            else ()
          val at = makeAtom (z, charge, isoOpt, expH, 0, isArom, stereo, amapOpt, [])
        in
          (at, hasHSpec, i6 + 1)
        end

      fun parseOrganicAtom (idx : int) : ChemMol.atom * int =
        let
          val c = String.sub (smi, idx)
        in
          if c = #"*" then
            (makeAtom (0, 0, NONE, 0, 0, false, ChemMol.AtomStereoNone, NONE, []), idx + 1)
          else if c = #"C" then
            if idx + 1 < nLen andalso String.sub (smi, idx + 1) = #"l" then
              (makeAtom (17, 0, NONE, 0, 0, false, ChemMol.AtomStereoNone, NONE, []), idx + 2)
            else
              (makeAtom (6, 0, NONE, 0, 0, false, ChemMol.AtomStereoNone, NONE, []), idx + 1)
          else if c = #"B" then
            if idx + 1 < nLen andalso String.sub (smi, idx + 1) = #"r" then
              (makeAtom (35, 0, NONE, 0, 0, false, ChemMol.AtomStereoNone, NONE, []), idx + 2)
            else
              (makeAtom (5, 0, NONE, 0, 0, false, ChemMol.AtomStereoNone, NONE, []), idx + 1)
          else
            let
              val (z, isAr) =
                case c of
                  #"N" => (7, false)
                | #"O" => (8, false)
                | #"P" => (15, false)
                | #"S" => (16, false)
                | #"F" => (9, false)
                | #"I" => (53, false)
                | #"b" => (5, true)
                | #"c" => (6, true)
                | #"n" => (7, true)
                | #"o" => (8, true)
                | #"p" => (15, true)
                | #"s" => (16, true)
                | _ =>
                    ChemError.fail (ChemError.Syntax, "SMI-CHAR",
                      "unexpected character '" ^ String.str c ^ "' at index " ^ Int.toString idx)
            in
              (makeAtom (z, 0, NONE, 0, 0, isAr, ChemMol.AtomStereoNone, NONE, []), idx + 1)
            end
        end

      fun parseBondSymbol (c : char) : (ChemMol.bond_order option * ChemMol.bond_dir) option =
        case c of
          #"-" => SOME (SOME ChemMol.Single, ChemMol.DirNone)
        | #"=" => SOME (SOME ChemMol.Double, ChemMol.DirNone)
        | #"#" => SOME (SOME ChemMol.Triple, ChemMol.DirNone)
        | #"$" => SOME (SOME ChemMol.Quadruple, ChemMol.DirNone)
        | #":" => SOME (SOME ChemMol.Aromatic, ChemMol.DirNone)
        | #"/" => SOME (SOME ChemMol.Single, ChemMol.DirUp)
        | #"\\" => SOME (SOME ChemMol.Single, ChemMol.DirDown)
        | _ => NONE

      (* Iterative main loop state *)
      val branchStack : (int option * pending_bond) list ref = ref []
      val branchDepth = ref 0
      val ringMap : ring_entry IntMap.map ref = ref IntMap.empty

      fun loop (i : int, currAtom : int option, pending : pending_bond, hasPendingBond : bool) : unit =
        if i >= nLen then
          let
            val () =
              if not (List.null (!branchStack)) then
                ChemError.fail (ChemError.Syntax, "SMI-UNCLOSED-BRANCH",
                  "unclosed '(' in SMILES")
              else if hasPendingBond then
                ChemError.fail (ChemError.Syntax, "SMI-TRAILING-BOND",
                  "dangling bond at end of SMILES")
              else if not (IntMap.isEmpty (!ringMap)) then
                ChemError.fail (ChemError.Syntax, "SMI-UNCLOSED-RING",
                  "unclosed ring closure in SMILES")
              else ()
          in
            ()
          end
        else
          let
            val c = String.sub (smi, i)
          in
            if c = #"(" then
              let
                val depth = !branchDepth + 1
                val () =
                  if depth > maxDepth then
                    ChemError.fail (ChemError.LimitExceeded, "SMI-BRANCH-DEPTH",
                      "SMILES branch depth exceeds maxSmilesBranchDepth " ^ Int.toString maxDepth)
                  else if not (isSome currAtom) orelse hasPendingBond then
                    ChemError.fail (ChemError.Syntax, "SMI-BRANCH-POS",
                      "unexpected '(' at index " ^ Int.toString i)
                  else ()
              in
                branchDepth := depth;
                branchStack := (currAtom, noPendingBond) :: !branchStack;
                loop (i + 1, currAtom, noPendingBond, false)
              end
            else if c = #")" then
              (case !branchStack of
                 [] =>
                   ChemError.fail (ChemError.Syntax, "SMI-UNMATCHED-RPAREN",
                     "unmatched ')' at index " ^ Int.toString i)
               | (savedAtom, _) :: rest =>
                   if hasPendingBond then
                     ChemError.fail (ChemError.Syntax, "SMI-BRANCH-BOND",
                       "dangling bond before ')' at index " ^ Int.toString i)
                   else
                     (branchDepth := !branchDepth - 1;
                      branchStack := rest;
                      loop (i + 1, savedAtom, noPendingBond, false)))
            else if c = #"." then
              if hasPendingBond orelse not (isSome currAtom) orelse not (List.null (!branchStack)) then
                ChemError.fail (ChemError.Syntax, "SMI-DOT",
                  "invalid '.' fragment separator at index " ^ Int.toString i)
              else
                loop (i + 1, NONE, noPendingBond, false)
            else if isDigit c orelse c = #"%" then
              (case currAtom of
                 NONE =>
                   ChemError.fail (ChemError.Syntax, "SMI-RING-NOATOM",
                     "ring closure without preceding atom at index " ^ Int.toString i)
               | SOME u =>
                   let
                     val (rNum, nextI) =
                       if isDigit c then (Char.ord c - Char.ord #"0", i + 1)
                       else if i + 1 < nLen andalso String.sub (smi, i + 1) = #"(" then
                         let
                           val (num, j) = parseUint (i + 2, 6)
                         in
                           if j = i + 2 orelse j >= nLen orelse String.sub (smi, j) <> #")" then
                             ChemError.fail (ChemError.Syntax, "SMI-RING-PAREN",
                               "malformed %(...) ring closure at index " ^ Int.toString i)
                           else (num, j + 1)
                         end
                       else if i + 2 < nLen andalso isDigit (String.sub (smi, i + 1))
                               andalso isDigit (String.sub (smi, i + 2)) then
                         let
                           val d1 = Char.ord (String.sub (smi, i + 1)) - Char.ord #"0"
                           val d2 = Char.ord (String.sub (smi, i + 2)) - Char.ord #"0"
                         in
                           (d1 * 10 + d2, i + 3)
                         end
                       else
                         ChemError.fail (ChemError.Syntax, "SMI-RING-PCT",
                           "malformed % ring closure at index " ^ Int.toString i)
                     val slot = ~100 - (!nextSlotId)
                     val () = nextSlotId := !nextSlotId + 1
                     val () = appendLig (u, slot)
                   in
                     case IntMap.find (!ringMap, rNum) of
                       NONE =>
                         (ringMap := IntMap.insert (!ringMap, rNum, {
                            atom = u,
                            slotId = slot,
                            order = #order pending,
                            dir = #dir pending
                          });
                          loop (nextI, SOME u, noPendingBond, false))
                     | SOME openEnt =>
                         let
                           val v = #atom openEnt
                           val () =
                             if u = v then
                               ChemError.fail (ChemError.Syntax, "SMI-RING-SELF",
                                 "self-loop ring closure " ^ Int.toString rNum)
                             else ()
                           val ordOpt =
                             case (#order openEnt, #order pending) of
                               (NONE, x) => x
                             | (x, NONE) => x
                             | (SOME o1, SOME o2) =>
                                 if o1 = o2 then SOME o1
                                 else ChemError.fail (ChemError.Syntax, "SMI-RING-ORD",
                                   "conflicting bond orders on ring closure " ^ Int.toString rNum)
                           val (dir, dirFromV) =
                             case (#dir openEnt, #dir pending) of
                               (ChemMol.DirNone, d2) => (d2, false) (* from u (closing) to v (opening) *)
                             | (d1, ChemMol.DirNone) => (d1, true) (* from v (opening) to u (closing) *)
                             | (d1, d2) =>
                                 if d1 = flipDir d2 then (d1, true)
                                 else ChemError.fail (ChemError.Stereo, "SMI-RING-DIR",
                                   "conflicting bond directions on ring closure " ^ Int.toString rNum)
                         in
                           ringMap := IntMap.remove (!ringMap, rNum);
                           slotToNbr := IntMap.insert (!slotToNbr, #slotId openEnt, u);
                           slotToNbr := IntMap.insert (!slotToNbr, slot, v);
                           connectAtoms (v, u, ordOpt, dir, dirFromV);
                           loop (nextI, SOME u, noPendingBond, false)
                         end
                   end)
            else
              case parseBondSymbol c of
                SOME (ordOpt, dir) =>
                  if hasPendingBond orelse not (isSome currAtom) then
                    ChemError.fail (ChemError.Syntax, "SMI-BOND-POS",
                      "unexpected bond symbol at index " ^ Int.toString i)
                  else
                    loop (i + 1, currAtom, {order = ordOpt, dir = dir}, true)
              | NONE =>
                  let
                    val (at, isBrk, hasHSpec, nextI) =
                      if c = #"[" then
                        let val (a, hs, j) = parseBracketAtom i
                        in (a, true, hs, j)
                        end
                      else
                        let val (a, j) = parseOrganicAtom i
                        in (a, false, false, j)
                        end
                    val u = addAtomWithArom (at, isBrk, hasHSpec)
                    val () =
                      case currAtom of
                        NONE => ()
                      | SOME prev =>
                          (appendLig (prev, u);
                           appendLig (u, prev);
                           connectAtoms (prev, u, #order pending, #dir pending, true))
                    val () =
                      if #explicitH at = 1 andalso
                         (#stereo at = ChemMol.TetraCW orelse #stereo at = ChemMol.TetraCCW)
                      then appendLig (u, ~1)
                      else ()
                  in
                    loop (nextI, SOME u, noPendingBond, false)
                  end
          end

      val () = loop (0, NONE, noPendingBond, false)
      val mol0 = ChemMol.Builder.freeze bld
      val n = ChemMol.atomCount mol0
      val bld2 = ChemMol.Builder.fromMol mol0

      (* Reconcile tetrahedral parity from SMILES ligand order to ChemMol bond_id order
         and infer radical count for main-group non-aromatic bracket atoms with explicit valence deficit *)
      fun postProcessAtom a =
        if a >= n then ()
        else
          let
            val at = ChemMol.atom (mol0, a)
            val nbrs = ChemMol.neighbors (mol0, a)
            val isBrk = DynArray.sub (isBracketAtom, a)

            val st' =
              case #stereo at of
                ChemMol.TetraCW =>
                  let
                    val rawSmilesOrder =
                      List.map (fn x =>
                        if x <= ~100 then
                          case IntMap.find (!slotToNbr, x) of SOME v => v | NONE => x
                        else x) (List.rev (DynArray.sub (ligOrders, a)))
                    val smilesLigs =
                      if List.length rawSmilesOrder = 3 andalso #explicitH at = 0 then
                        rawSmilesOrder @ [~1]
                      else rawSmilesOrder
                    val molNbrIds = List.map #1 nbrs
                    val molLigs =
                      if List.length molNbrIds = 3 then molNbrIds @ [~1]
                      else molNbrIds
                  in
                    if List.length smilesLigs = 4 andalso List.length molLigs = 4
                       andalso parityIsOdd (smilesLigs, molLigs)
                    then ChemMol.TetraCCW
                    else ChemMol.TetraCW
                  end
              | ChemMol.TetraCCW =>
                  let
                    val rawSmilesOrder =
                      List.map (fn x =>
                        if x <= ~100 then
                          case IntMap.find (!slotToNbr, x) of SOME v => v | NONE => x
                        else x) (List.rev (DynArray.sub (ligOrders, a)))
                    val smilesLigs =
                      if List.length rawSmilesOrder = 3 andalso #explicitH at = 0 then
                        rawSmilesOrder @ [~1]
                      else rawSmilesOrder
                    val molNbrIds = List.map #1 nbrs
                    val molLigs =
                      if List.length molNbrIds = 3 then molNbrIds @ [~1]
                      else molNbrIds
                  in
                    if List.length smilesLigs = 4 andalso List.length molLigs = 4
                       andalso parityIsOdd (smilesLigs, molLigs)
                    then ChemMol.TetraCW
                    else ChemMol.TetraCCW
                  end
              | other => other

            (* Bracket atoms in SMILES have fixed explicit H (no implicit H).
               For common organic/main-group radical species like [CH3], [O], or [c]1ccccc1,
               compute missing valence as radical count so sanitize preserves explicitH-only H count. *)
            val rad' =
              if not isBrk orelse #radicals at > 0 then #radicals at
              else
                let
                  val z = #atomicNum at
                  val q = #formalCharge at
                  val isOrganicMain =
                    z = 6 orelse z = 7 orelse z = 8 orelse z = 9 orelse z = 14
                    orelse z = 15 orelse z = 16 orelse z = 17 orelse z = 35 orelse z = 53
                in
                  if not isOrganicMain then #radicals at
                  else
                    let
                      val (nonAromBVal, aromCnt) =
                        List.foldl (fn ((_, b), (na, ar)) =>
                          case #order (ChemMol.bond (mol0, b)) of
                            ChemMol.Single => (na + 1, ar)
                          | ChemMol.Double => (na + 2, ar)
                          | ChemMol.Triple => (na + 3, ar)
                          | ChemMol.Quadruple => (na + 4, ar)
                          | ChemMol.Aromatic => (na, ar + 1)
                          | _ => (na + 1, ar)) (0, 0) nbrs
                      val aromPiBonus =
                        if #aromatic at andalso aromCnt > 0
                           andalso (z = 6 orelse z = 14 orelse z = 7 orelse z = 15)
                        then
                          if z = 7 andalso q = 0 andalso #explicitH at > 0 then 0
                          else 1
                        else 0
                      val expVal = nonAromBVal + aromCnt + aromPiBonus + #explicitH at
                      val defVals = ChemElement.defaultValences z
                      val adjVals =
                        if z = 6 orelse z = 14 then
                          List.map (fn v => Int.max (0, v - Int.abs q)) defVals
                        else if z = 7 orelse z = 15 orelse z = 8 orelse z = 16
                                orelse z = 9 orelse z = 17 orelse z = 35 orelse z = 53 then
                          List.map (fn v => Int.max (0, v + q)) defVals
                        else defVals
                    in
                      case adjVals of
                        [] => 0
                      | minV :: _ =>
                          if expVal < minV then minV - expVal else 0
                    end
                end
          in
            ChemMol.Builder.setAtom (bld2, a, {
              atomicNum = #atomicNum at,
              formalCharge = #formalCharge at,
              isotope = #isotope at,
              explicitH = #explicitH at,
              implicitH = #implicitH at,
              radicals = rad',
              aromatic = #aromatic at,
              hybridization = #hybridization at,
              stereo = st',
              cip = #cip at,
              atomMap = #atomMap at,
              props = #props at
            });
            postProcessAtom (a + 1)
          end
      val () = postProcessAtom 0
      val molFinal = ChemMol.Builder.freeze bld2
      val idMap = Vector.tabulate (n, fn i => i)
    in
      (molFinal, idMap, tail)
    end

  fun parseUnsanitized (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    #1 (parseSmilesCore (lim, s))

  fun sanitizeSmilesMol (opts : ChemPerceive.sanitize_options, mol : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val aromBondIdx =
        let
          fun collect (b, acc) =
            if b >= m then List.rev acc
            else if #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic then
              collect (b + 1, b :: acc)
            else collect (b + 1, acc)
        in
          collect (0, [])
        end
      val aromRadAtoms =
        let
          fun collectA (a, acc) =
            if a >= n then List.rev acc
            else
              let val at = ChemMol.atom (mol, a)
              in
                if #aromatic at andalso #radicals at > 0 then
                  collectA (a + 1, (a, #radicals at) :: acc)
                else collectA (a + 1, acc)
              end
        in
          collectA (0, [])
        end
    in
      if List.null aromBondIdx then
        ChemPerceive.sanitize opts mol
      else
        let
          val molPrep =
            if List.null aromRadAtoms then mol
            else
              let
                val bld = ChemMol.Builder.fromMol mol
                val () = List.app (fn (a, _) =>
                  let val at = ChemMol.atom (mol, a)
                  in
                    ChemMol.Builder.setAtom (bld, a, {
                      atomicNum = #atomicNum at,
                      formalCharge = #formalCharge at,
                      isotope = #isotope at,
                      explicitH = #explicitH at,
                      implicitH = #implicitH at,
                      radicals = 0,
                      aromatic = #aromatic at,
                      hybridization = #hybridization at,
                      stereo = #stereo at,
                      cip = #cip at,
                      atomMap = #atomMap at,
                      props = #props at
                    })
                  end) aromRadAtoms
              in
                ChemMol.Builder.freeze bld
              end
          val kek = ChemPerceive.kekulize {clearAromaticFlags = true} molPrep
          val san = ChemPerceive.sanitize opts kek
          val () =
            List.app (fn b =>
              if #aromatic (ChemMol.bond (san, b)) then ()
              else ChemError.fail (ChemError.Aromaticity, "SMI-AROM-INVALID",
                "bond " ^ Int.toString b ^ " marked aromatic outside valid aromatic ring"))
              aromBondIdx
        in
          if List.null aromRadAtoms then san
          else
            let
              val bld2 = ChemMol.Builder.fromMol san
              val () = List.app (fn (a, r) =>
                let val at = ChemMol.atom (san, a)
                in
                  ChemMol.Builder.setAtom (bld2, a, {
                    atomicNum = #atomicNum at,
                    formalCharge = #formalCharge at,
                    isotope = #isotope at,
                    explicitH = #explicitH at,
                    implicitH = 0,
                    radicals = r,
                    aromatic = #aromatic at,
                    hybridization = #hybridization at,
                    stereo = #stereo at,
                    cip = #cip at,
                    atomMap = #atomMap at,
                    props = #props at
                  })
                end) aromRadAtoms
            in
              ChemMol.Builder.freeze bld2
            end
        end
    end

  fun parseWith (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    let
      val (mol, _, _) = parseSmilesCore (lim, s)
      val opts = {
        aromaticity = #aromaticity ChemPerceive.defaultOptions,
        assignCip = #assignCip ChemPerceive.defaultOptions,
        kekulizeCheck = #kekulizeCheck ChemPerceive.defaultOptions,
        limits = lim
      }
    in
      sanitizeSmilesMol (opts, mol)
    end

  fun parse (s : string) : ChemMol.t =
    parseWith ChemLimits.defaults s

  (* ---- CXSMILES Parser ---- *)

  fun splitOn (sep : char, s : string) : string list =
    String.fields (fn c => c = sep) s

  fun trim (s : string) : string =
    Substring.string (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun parseIntStrict (s : string) : int =
    let
      val t = trim s
      val n = String.size t
      fun allDigs i =
        if i >= n then true
        else isDigit (String.sub (t, i)) andalso allDigs (i + 1)
    in
      if n = 0 then
        ChemError.fail (ChemError.Syntax, "CX-INT", "empty integer in CXSMILES")
      else
        let
          val c0 = String.sub (t, 0)
          val (isNeg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
        in
          if start >= n orelse not (allDigs start) then
            ChemError.fail (ChemError.Syntax, "CX-INT", "invalid integer '" ^ s ^ "' in CXSMILES")
          else
            let
              val digits = if start = 0 then t else String.substring (t, start, n - start)
              val clean = if isNeg then "~" ^ digits else digits
            in
              (case Int.fromString clean of
                 SOME v => v
               | NONE => ChemError.fail (ChemError.Syntax, "CX-INT", "invalid integer '" ^ s ^ "' in CXSMILES"))
              handle Overflow =>
                ChemError.fail (ChemError.Syntax, "CX-INT", "integer overflow '" ^ s ^ "' in CXSMILES")
            end
        end
    end

  fun parseRealStrict (s : string) : real =
    let
      val t = trim s
      val n = String.size t
      fun scanDigs i = if i < n andalso isDigit (String.sub (t, i)) then scanDigs (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"+" orelse String.sub (t, 0) = #"-") then 1
        else 0
      val i1 = scanDigs i0
      val hasInt = i1 > i0
      val (hasDot, dotPos, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigs (i1 + 1)
          in (true, i1, j, j > i1 + 1)
          end
        else (false, ~1, i1, false)
      val (valid, expPos) =
        if not (hasInt orelse hasFrac) then (false, ~1)
        else if i2 = n then (true, ~1)
        else
          let val ec = String.sub (t, i2)
          in
            if ec <> #"e" andalso ec <> #"E" then (false, ~1)
            else
              let
                val e0 = i2 + 1
                val e1 =
                  if e0 < n andalso (String.sub (t, e0) = #"+" orelse String.sub (t, e0) = #"-") then
                    e0 + 1
                  else e0
                val e2 = scanDigs e1
              in
                (e2 > e1 andalso e2 = n, i2)
              end
          end
    in
      if not valid then
        ChemError.fail (ChemError.Syntax, "CX-REAL", "invalid float '" ^ s ^ "' in CXSMILES")
      else
        let
          val buf = CharBuf.new (n + 2)
          fun emit i =
            if i >= n then ()
            else
              let val c = String.sub (t, i)
              in
                if i = 0 andalso c = #"+" then emit (i + 1)
                else if i = 0 andalso c = #"-" then (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else if hasDot andalso not hasFrac andalso i = dotPos then
                  (CharBuf.pushChar (buf, #"."); CharBuf.pushChar (buf, #"0"); emit (i + 1))
                else if i = expPos then
                  (CharBuf.pushChar (buf, #"e"); emit (i + 1))
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"+" then
                  emit (i + 1)
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"-" then
                  (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else
                  (CharBuf.pushChar (buf, c); emit (i + 1))
              end
          val () = emit 0
        in
          (case Real.fromString (CharBuf.toString buf) of
             SOME v =>
               if Real.isFinite v then v
               else ChemError.fail (ChemError.Syntax, "CX-REAL", "non-finite float in CXSMILES")
           | NONE => ChemError.fail (ChemError.Syntax, "CX-REAL", "invalid float '" ^ s ^ "' in CXSMILES"))
          handle Overflow =>
            ChemError.fail (ChemError.Syntax, "CX-REAL", "float overflow in CXSMILES")
        end
    end

  fun parseCxSmiles (s : string) : ChemMol.t =
    let
      val () = checkInputLimit (ChemLimits.defaults, s)
      val (mol0, _, tail) = parseSmilesCore (ChemLimits.defaults, s)
      val t = trim tail
    in
      if t = "" orelse String.sub (t, 0) <> #"|" then
        sanitizeSmilesMol (ChemPerceive.defaultOptions, mol0)
      else
        let
          val lenT = String.size t
          fun findBar i =
            if i >= lenT then NONE
            else if String.sub (t, i) = #"|" then SOME i
            else findBar (i + 1)
          val endBar =
            case findBar 1 of
              SOME idx => idx
            | NONE =>
                ChemError.fail (ChemError.Syntax, "CX-UNCLOSED", "unclosed '|' in CXSMILES")
          val body = String.substring (t, 1, endBar - 1)
          val restTitle =
            if endBar + 1 < lenT then trim (String.substring (t, endBar + 1, lenT - endBar - 1))
            else ""
          val n = ChemMol.atomCount mol0
          val atomArr = Array.tabulate (n, fn i => ChemMol.atom (mol0, i))
          val bld = ChemMol.Builder.fromMol mol0
          val () = if restTitle <> "" then ChemMol.Builder.setTitle (bld, restTitle) else ()

          (* Split top-level comma items, respecting (...) and $...$ *)
          fun splitCxItems (str : string) : string list =
            let
              val L = String.size str
              fun go (i, paren, inDollar, start, acc) =
                if i >= L then
                  if inDollar then
                    ChemError.fail (ChemError.Syntax, "CX-UNCLOSED", "unclosed '$' in CXSMILES")
                  else if paren > 0 then
                    ChemError.fail (ChemError.Syntax, "CX-UNCLOSED", "unclosed '(' in CXSMILES")
                  else
                    let val last = String.substring (str, start, L - start)
                    in List.rev (if last = "" then acc else last :: acc)
                    end
                else
                  let val c = String.sub (str, i)
                  in
                    if c = #"$" then go (i + 1, paren, not inDollar, start, acc)
                    else if inDollar then go (i + 1, paren, inDollar, start, acc)
                    else if c = #"(" then go (i + 1, paren + 1, false, start, acc)
                    else if c = #")" then
                      if paren <= 0 then
                        ChemError.fail (ChemError.Syntax, "CX-UNCLOSED", "unmatched ')' in CXSMILES")
                      else go (i + 1, paren - 1, false, start, acc)
                    else if c = #"," andalso paren = 0 then
                      go (i + 1, 0, false, i + 1, String.substring (str, start, i - start) :: acc)
                    else go (i + 1, paren, false, start, acc)
                  end
            in
              go (0, 0, false, 0, [])
            end

          fun checkAtomIdx a =
            if a >= 0 andalso a < n then a
            else ChemError.fail (ChemError.Syntax, "CX-ATOM-IDX",
              "CXSMILES atom index " ^ Int.toString a ^ " out of range")

          fun parseAtomIdxList str =
            if trim str = "" then []
            else List.map (fn x => checkAtomIdx (parseIntStrict x)) (splitOn (#",", str))

          fun applyAtomProp (a : int, k : string, v : string) : unit =
            let
              val at = Array.sub (atomArr, a)
              val at' = {
                atomicNum = #atomicNum at,
                formalCharge = #formalCharge at,
                isotope = #isotope at,
                explicitH = #explicitH at,
                implicitH = #implicitH at,
                radicals = #radicals at,
                aromatic = #aromatic at,
                hybridization = #hybridization at,
                stereo = #stereo at,
                cip = #cip at,
                atomMap = #atomMap at,
                props = (k, v) :: #props at
              }
            in
              Array.update (atomArr, a, at');
              ChemMol.Builder.setAtom (bld, a, at')
            end

          fun applyRadical (a : int, rVal : int) : unit =
            let
              val at = Array.sub (atomArr, a)
              val at' = {
                atomicNum = #atomicNum at,
                formalCharge = #formalCharge at,
                isotope = #isotope at,
                explicitH = #explicitH at,
                implicitH = #implicitH at,
                radicals = rVal,
                aromatic = #aromatic at,
                hybridization = #hybridization at,
                stereo = #stereo at,
                cip = #cip at,
                atomMap = #atomMap at,
                props = #props at
              }
            in
              Array.update (atomArr, a, at');
              ChemMol.Builder.setAtom (bld, a, at')
            end

          fun handleItem (rawItem : string) : unit =
            let val item = trim rawItem
            in
              if item = "" then ()
              else if String.isPrefix "(" item andalso String.isSuffix ")" item then
                let
                  val inner = String.substring (item, 1, String.size item - 2)
                  val tuples = splitOn (#";", inner)
                  val pts =
                    List.map (fn tp =>
                      case splitOn (#",", tp) of
                        [xs, ys] => Geom3d.pt3 (parseRealStrict xs, parseRealStrict ys, 0.0)
                      | [xs, ys, zs] => Geom3d.pt3 (parseRealStrict xs, parseRealStrict ys, parseRealStrict zs)
                      | _ => ChemError.fail (ChemError.Syntax, "CX-COORDS",
                          "invalid coordinate tuple in CXSMILES")) tuples
                in
                  if List.length pts <> n then
                    ChemError.fail (ChemError.Format, "CX-COORDS-LEN",
                      "CXSMILES coordinate count does not match atom count")
                  else
                    let
                      val is3d = List.exists (fn p => Real.abs (#z p) > 1.0e~6) pts
                    in
                      ChemMol.Builder.setConformer (bld, {
                        id = 0,
                        is3d = is3d,
                        coords = Vector.fromList pts
                      })
                    end
                end
              else if String.isPrefix "$" item andalso String.isSuffix "$" item then
                let
                  val inner = String.substring (item, 1, String.size item - 2)
                  val (key, payload) =
                    if String.isPrefix "_AV:" inner then
                      ("cxValue", String.substring (inner, 4, String.size inner - 4))
                    else ("cxLabel", inner)
                  val vals = splitOn (#";", payload)
                  fun setAll (_, []) = ()
                    | setAll (i, v :: vs) =
                        (if i < n andalso v <> "" then applyAtomProp (i, key, v) else ();
                         setAll (i + 1, vs))
                in
                  setAll (0, vals)
                end
              else if String.isPrefix "a:" item then
                let
                  val ids = parseAtomIdxList (String.substring (item, 2, String.size item - 2))
                in
                  ChemMol.Builder.addStereoGroup (bld, {kind = ChemMol.StereoAbs, atoms = ids})
                end
              else if String.isPrefix "o" item then
                (case String.fields (fn c => c = #":") item of
                   [hdr, rest] =>
                     let
                       val grpNum = parseIntStrict (String.substring (hdr, 1, String.size hdr - 1))
                       val () =
                         if grpNum <= 0 then
                           ChemError.fail (ChemError.Syntax, "CX-STEREO-GRP",
                             "CXSMILES stereo group number must be positive")
                         else ()
                       val ids = parseAtomIdxList rest
                     in
                       ChemMol.Builder.addStereoGroup (bld, {kind = ChemMol.StereoOr grpNum, atoms = ids})
                     end
                 | _ => ())
              else if String.isPrefix "&" item then
                (case String.fields (fn c => c = #":") item of
                   [hdr, rest] =>
                     let
                       val grpNum = parseIntStrict (String.substring (hdr, 1, String.size hdr - 1))
                       val () =
                         if grpNum <= 0 then
                           ChemError.fail (ChemError.Syntax, "CX-STEREO-GRP",
                             "CXSMILES stereo group number must be positive")
                         else ()
                       val ids = parseAtomIdxList rest
                     in
                       ChemMol.Builder.addStereoGroup (bld, {kind = ChemMol.StereoAnd grpNum, atoms = ids})
                     end
                 | _ => ())
              else if String.isPrefix "^" item then
                (case String.fields (fn c => c = #":") item of
                   [hdr, rest] =>
                     let
                       val radVal = parseIntStrict (String.substring (hdr, 1, String.size hdr - 1))
                       val () =
                         if radVal < 0 then
                           ChemError.fail (ChemError.Syntax, "CX-RAD",
                             "CXSMILES radical count cannot be negative")
                         else ()
                       val ids = parseAtomIdxList rest
                     in
                       List.app (fn a => applyRadical (a, radVal)) ids
                     end
                 | _ => ())
              else if String.isPrefix "atomProp:" item then
                let
                  val rest = String.substring (item, 9, String.size item - 9)
                  val parts = splitOn (#":", rest)
                  fun loopP (aStr :: k :: v :: ps) =
                        (applyAtomProp (checkAtomIdx (parseIntStrict aStr), k, v);
                         loopP ps)
                    | loopP _ = ()
                in
                  loopP parts
                end
              else if String.isPrefix "rg:" item orelse String.isPrefix "c:" item
                      orelse String.isPrefix "t:" item orelse String.isPrefix "m:" item
                      orelse String.isPrefix "wU:" item orelse String.isPrefix "wD:" item
                      orelse String.isPrefix "wE:" item then
                ChemMol.Builder.setProp (bld, "cxsmiles_ext", item)
              else ()
            end

          val () = List.app handleItem (splitCxItems body)
          val mol1 = ChemMol.Builder.freeze bld
        in
          sanitizeSmilesMol (ChemPerceive.defaultOptions, mol1)
        end
    end

  (* ---- SMILES Writer (Canonical / Non-Canonical / Isomeric / Kekule) ---- *)

  fun isOrganicSubsetNeutral (at : ChemMol.atom, isomeric : bool) : bool =
    let
      val z = #atomicNum at
      val q = #formalCharge at
      val rad = #radicals at
      val iso = #isotope at
      val amap = #atomMap at
      val st = if isomeric then #stereo at else ChemMol.AtomStereoNone
      val orgZ =
        z = 5 orelse z = 6 orelse z = 7 orelse z = 8 orelse z = 9
        orelse z = 15 orelse z = 16 orelse z = 17 orelse z = 35 orelse z = 53
    in
      orgZ andalso q = 0 andalso rad = 0 andalso not (isSome iso) andalso not (isSome amap)
      andalso st = ChemMol.AtomStereoNone
      andalso not (#aromatic at andalso (z = 7 orelse z = 15) andalso (#explicitH at + #implicitH at > 0))
      andalso not (#aromatic at andalso (z = 9 orelse z = 17 orelse z = 35 orelse z = 53))
    end

  fun needsBracket (mol : ChemMol.t, a : int, isomeric : bool) : bool =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
    in
      if z = 0 then
        isSome (#isotope at) orelse #formalCharge at <> 0 orelse isSome (#atomMap at)
        orelse (isomeric andalso #stereo at <> ChemMol.AtomStereoNone)
      else if not (isOrganicSubsetNeutral (at, isomeric)) then true
      else
        (* Also check if explicitH + implicitH differs from ChemPerceive default implicit H *)
        let
          val totH = #explicitH at + #implicitH at
          val nbrs = ChemMol.neighbors (mol, a)
          val expBVal =
            List.foldl (fn ((_, b), acc) =>
              case #order (ChemMol.bond (mol, b)) of
                ChemMol.Single => acc + 1
              | ChemMol.Double => acc + 2
              | ChemMol.Triple => acc + 3
              | ChemMol.Quadruple => acc + 4
              | ChemMol.Aromatic => acc + 1
              | _ => acc + 1) 0 nbrs
          val hasArom = #aromatic at orelse List.exists (fn (_, b) =>
            #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic) nbrs
        in
          if hasArom then
            (z = 7 orelse z = 15) andalso totH > 0
          else
            let
              val defVals = ChemElement.defaultValences z
              fun findMin [] = 0
                | findMin (v :: vs) = if expBVal <= v then v - expBVal else findMin vs
              val expectedH = findMin defVals
            in
              totH <> expectedH
            end
        end
    end

  fun writeSmilesWithMapping {isomeric : bool, canonical : bool, kekule : bool} (mol0 : ChemMol.t)
      : string * int array =
    let
      val mol =
        if kekule then
          let
            val m = ChemMol.bondCount mol0
            fun hasArom b =
              if b >= m then false
              else if #order (ChemMol.bond (mol0, b)) = ChemMol.Aromatic then true
              else hasArom (b + 1)
          in
            if hasArom 0 then ChemPerceive.kekulize {clearAromaticFlags = true} mol0
            else mol0
          end
        else mol0

      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then ("", Array.array (0, 0))
      else
        let
          val ranks =
            if canonical then
              ChemPerceive.canonicalRanks {breakTies = true, includeStereo = isomeric} mol
            else
              Vector.tabulate (n, fn i => i)

          fun atomKey a = Vector.sub (ranks, a)

          (* Connected components *)
          val compVisited = Array.array (n, false)
          fun collectComp start =
            let
              val q = DynArray.new (16, 0)
              val () = Array.update (compVisited, start, true)
              val () = DynArray.push (q, start)
              fun bfs h =
                if h >= DynArray.length q then ()
                else
                  let val u = DynArray.sub (q, h)
                  in
                    List.app (fn (v, _) =>
                      if not (Array.sub (compVisited, v)) then
                        (Array.update (compVisited, v, true); DynArray.push (q, v))
                      else ()) (ChemMol.neighbors (mol, u));
                    bfs (h + 1)
                  end
            in
              bfs 0;
              DynArray.toList q
            end
          val comps =
            let
              fun scan (a, acc) =
                if a >= n then List.rev acc
                else if Array.sub (compVisited, a) then scan (a + 1, acc)
                else scan (a + 1, collectComp a :: acc)
            in
              scan (0, [])
            end

          (* Double-bond stereo direction assignment *)
          val bondDirMap : (int * ChemMol.bond_dir) option array = Array.array (m, NONE)
          val bondDirGroup : int array = Array.array (m, 0)
          val nextDirGroup = ref 1
          val () =
            if not isomeric then ()
            else
              let
                fun relDirVal (u : int, b : int) : int =
                  case Array.sub (bondDirMap, b) of
                    NONE => 0
                  | SOME (srcA, d) =>
                      if srcA = u then
                        (case d of ChemMol.DirUp => 1 | ChemMol.DirDown => ~1 | _ => 0)
                      else
                        (case d of ChemMol.DirUp => ~1 | ChemMol.DirDown => 1 | _ => 0)

                val ringMaskOpt =
                  case ChemMol.ringInfo mol of
                    SOME ri => SOME (#bondRingMembership ri)
                  | NONE => NONE

                fun assignDb b =
                  if b >= m then ()
                  else
                    let
                      val bd = ChemMol.bond (mol, b)
                      val st = #stereo bd
                      val inRing =
                        case ringMaskOpt of
                          SOME rm => Vector.sub (rm, b)
                        | NONE => false
                      val okRing =
                        if not inRing then true
                        else
                          case ChemMol.ringInfo mol of
                            NONE => true
                          | SOME ri =>
                              List.exists (fn {bonds, ...} =>
                                List.length bonds >= 8 andalso List.exists (fn rb => rb = b) bonds)
                                (#sssr ri)
                    in
                      if #order bd = ChemMol.Double andalso okRing
                         andalso (st = ChemMol.StereoCis orelse st = ChemMol.StereoTrans
                                  orelse st = ChemMol.StereoE orelse st = ChemMol.StereoZ)
                      then
                        let
                          val u = #src bd
                          val v = #dst bd
                          val uNbrs = List.filter (fn (x, _) => x <> v) (ChemMol.neighbors (mol, u))
                          val vNbrs = List.filter (fn (x, _) => x <> u) (ChemMol.neighbors (mol, v))
                          fun canUseDir bx =
                            #order (ChemMol.bond (mol, bx)) = ChemMol.Single
                            orelse #order (ChemMol.bond (mol, bx)) = ChemMol.Aromatic
                          val uCands = ListSort.sort (fn ((a1, _), (a2, _)) =>
                            Int.compare (atomKey a1, atomKey a2))
                            (List.filter (fn (_, bx) => canUseDir bx) uNbrs)
                          val vCands = ListSort.sort (fn ((a1, _), (a2, _)) =>
                            Int.compare (atomKey a1, atomKey a2))
                            (List.filter (fn (_, bx) => canUseDir bx) vNbrs)
                        in
                          case (uCands, vCands) of
                            ((xu, bu) :: _, (xv, bv) :: _) =>
                              let
                                val sameSideRef =
                                  case (#stereoAtoms bd, st) of
                                    (SOME (s1, s2), ChemMol.StereoCis) => (xu = s1) = (xv = s2)
                                  | (SOME (s1, s2), ChemMol.StereoTrans) => (xu = s1) <> (xv = s2)
                                  | (_, ChemMol.StereoZ) =>
                                      let
                                        val isZ =
                                          case #stereoAtoms bd of
                                            SOME (s1, s2) => (xu = s1) = (xv = s2)
                                          | NONE => true
                                      in isZ
                                      end
                                  | (_, ChemMol.StereoE) =>
                                      let
                                        val isZ =
                                          case #stereoAtoms bd of
                                            SOME (s1, s2) => (xu = s1) = (xv = s2)
                                          | NONE => true
                                      in not isZ
                                      end
                                  | _ => true
                                val existingU =
                                  List.find (fn (_, bx) => isSome (Array.sub (bondDirMap, bx))) uCands
                                val existingV =
                                  List.find (fn (_, bx) => isSome (Array.sub (bondDirMap, bx))) vCands
                              in
                                case (existingU, existingV) of
                                  (SOME (eu, ebu), NONE) =>
                                    let
                                      val dEu = relDirVal (u, ebu)
                                      val dXu = if eu = xu then dEu else ~dEu
                                      val dXv = if sameSideRef then dXu else ~dXu
                                      val dirV = if dXv > 0 then ChemMol.DirUp else ChemMol.DirDown
                                      val g = Array.sub (bondDirGroup, ebu)
                                    in
                                      Array.update (bondDirMap, bv, SOME (v, dirV));
                                      Array.update (bondDirGroup, bv, g)
                                    end
                                | (NONE, SOME (ev, ebv)) =>
                                    let
                                      val dEv = relDirVal (v, ebv)
                                      val dXv = if ev = xv then dEv else ~dEv
                                      val dXu = if sameSideRef then dXv else ~dXv
                                      val dirU = if dXu > 0 then ChemMol.DirUp else ChemMol.DirDown
                                      val g = Array.sub (bondDirGroup, ebv)
                                    in
                                      Array.update (bondDirMap, bu, SOME (u, dirU));
                                      Array.update (bondDirGroup, bu, g)
                                    end
                                | (NONE, NONE) =>
                                    let
                                      (* Default: xu goes DOWN from u (so incoming parent->u is '/' DirUp!) *)
                                      val dXu = ~1
                                      val dXv = if sameSideRef then dXu else ~dXu
                                      val dirU = ChemMol.DirDown
                                      val dirV = if dXv > 0 then ChemMol.DirUp else ChemMol.DirDown
                                      val g = !nextDirGroup
                                    in
                                      nextDirGroup := g + 1;
                                      Array.update (bondDirMap, bu, SOME (u, dirU));
                                      Array.update (bondDirMap, bv, SOME (v, dirV));
                                      Array.update (bondDirGroup, bu, g);
                                      Array.update (bondDirGroup, bv, g)
                                    end
                                | (SOME _, SOME _) => ()
                              end
                          | _ => ()
                        end
                      else ();
                      assignDb (b + 1)
                    end
                val () = assignDb 0
              in
                ()
              end

          val outIndexOfAtom = Array.array (n, ~1)
          val nextOutIdx = ref 0

          fun writeComponent (compAtoms : int list) : string * int list =
            let
              val minRoot =
                List.foldl (fn (a, best) =>
                  if atomKey a < atomKey best then a else best) (hd compAtoms) (tl compAtoms)

              (* Pass 1: Iterative DFS to build spanning tree and classify back-edges *)
              val visited = Array.array (n, false)
              val parentOf = Array.array (n, ~1)
              val parentBond = Array.array (n, ~1)
              val childrenOf : (int * int) list array = Array.array (n, [])
              val openingsAt : (int * int) list array = Array.array (n, [])
              val closingsAt : (int * int) list array = Array.array (n, [])
              val bondSeen = Array.array (m, false)

              val sortedNbrs = Array.tabulate (n, fn a =>
                ListSort.sort (fn ((x1, _), (x2, _)) =>
                  Int.compare (atomKey x1, atomKey x2)) (ChemMol.neighbors (mol, a)))

              (* Iterative DFS stack: (u, remaining neighbors) *)
              val () = Array.update (visited, minRoot, true)
              val dfsStack = ref [(minRoot, Array.sub (sortedNbrs, minRoot))]
              val () =
                let
                  fun step () =
                    case !dfsStack of
                      [] => ()
                    | (u, []) :: rest => (dfsStack := rest; step ())
                    | (u, (v, b) :: nbrRest) :: rest =>
                        (dfsStack := (u, nbrRest) :: rest;
                         if Array.sub (bondSeen, b) then step ()
                         else if not (Array.sub (visited, v)) then
                           (Array.update (bondSeen, b, true);
                            Array.update (visited, v, true);
                            Array.update (parentOf, v, u);
                            Array.update (parentBond, v, b);
                            Array.update (childrenOf, u, (v, b) :: Array.sub (childrenOf, u));
                            dfsStack := (v, Array.sub (sortedNbrs, v)) :: !dfsStack;
                            step ())
                         else
                           (Array.update (bondSeen, b, true);
                            (* v is an already-visited ancestor of u *)
                            Array.update (openingsAt, v, (u, b) :: Array.sub (openingsAt, v));
                            Array.update (closingsAt, u, (v, b) :: Array.sub (closingsAt, u));
                            step ()))
                in
                  step ();
                  List.app (fn a =>
                    (Array.update (childrenOf, a, List.rev (Array.sub (childrenOf, a)));
                     Array.update (openingsAt, a, List.rev (Array.sub (openingsAt, a)));
                     Array.update (closingsAt, a, List.rev (Array.sub (closingsAt, a))))) compAtoms
                end

              (* Pass 2: Iterative SMILES emission *)
              val buf = CharBuf.new 64
              val compOutAtoms = ref []
              val usedRings = ref (Array.array (64, false))
              val ringNumOfBond : int array = Array.array (m, 0)

              fun allocRingNum () =
                let
                  val arr0 = !usedRings
                  val cap = Array.length arr0
                  fun findFree k =
                    if k >= cap then
                      let
                        val newCap = Int.max (cap * 2, k + 1)
                        val arr1 = Array.tabulate (newCap, fn i =>
                          if i < cap then Array.sub (arr0, i) else false)
                      in
                        Array.update (arr1, k, true);
                        usedRings := arr1;
                        k
                      end
                    else if not (Array.sub (arr0, k)) then
                      (Array.update (arr0, k, true); k)
                    else findFree (k + 1)
                in
                  findFree 1
                end

              fun freeRingNum k =
                let val arr = !usedRings
                in
                  if k >= 1 andalso k < Array.length arr then
                    Array.update (arr, k, false)
                  else ()
                end

              fun formatRingNum k =
                if k <= 9 then Int.toString k
                else if k <= 99 then "%" ^ Int.toString k
                else "%(" ^ Int.toString k ^ ")"

              val groupFlip : bool option array = Array.array (!nextDirGroup + 1, NONE)

              fun formatBondPrefix (fromA : int, toA : int, b : int) : string =
                let
                  val bd = ChemMol.bond (mol, b)
                  val dirStr =
                    case Array.sub (bondDirMap, b) of
                      NONE => ""
                    | SOME (srcA, d) =>
                        let
                          val rawD = if srcA = fromA then d else flipDir d
                          val g = Array.sub (bondDirGroup, b)
                          val effectiveD =
                            if not canonical then rawD
                            else
                              case Array.sub (groupFlip, g) of
                                NONE =>
                                  let val fl = (rawD = ChemMol.DirDown)
                                  in
                                    Array.update (groupFlip, g, SOME fl);
                                    if fl then flipDir rawD else rawD
                                  end
                              | SOME fl => if fl then flipDir rawD else rawD
                        in
                          case effectiveD of
                            ChemMol.DirUp => "/"
                          | ChemMol.DirDown => "\\"
                          | _ => ""
                        end
                in
                  if dirStr <> "" then dirStr
                  else
                    case #order bd of
                      ChemMol.Single =>
                        if #aromatic (ChemMol.atom (mol, fromA))
                           andalso #aromatic (ChemMol.atom (mol, toA)) then "-"
                        else ""
                    | ChemMol.Double => "="
                    | ChemMol.Triple => "#"
                    | ChemMol.Quadruple => "$"
                    | ChemMol.Aromatic => ""
                    | ChemMol.Dative => ""
                    | ChemMol.Hydrogen => ""
                    | ChemMol.BondAny => ""
                end

              datatype emit_action =
                  VisitAtom of int * int option (* atom, incoming bond option *)
                | EmitStr of string

              val emitStack = ref [VisitAtom (minRoot, NONE)]

              fun emitAtom (u : int, inBondOpt : int option) : unit =
                let
                  val at = ChemMol.atom (mol, u)
                  val p = Array.sub (parentOf, u)
                  val chs = Array.sub (childrenOf, u)
                  val closes = Array.sub (closingsAt, u)
                  val opens = Array.sub (openingsAt, u)

                  (* Emit incoming bond prefix *)
                  val () =
                    case inBondOpt of
                      NONE => ()
                    | SOME b => CharBuf.pushString (buf, formatBondPrefix (p, u, b))

                  (* Record output atom index *)
                  val outIdx = !nextOutIdx
                  val () = nextOutIdx := outIdx + 1
                  val () = Array.update (outIndexOfAtom, u, outIdx)
                  val () = compOutAtoms := u :: !compOutAtoms

                  (* Determine bracket vs organic subset and chirality *)
                  val brk = needsBracket (mol, u, isomeric)
                  val totH = #explicitH at + #implicitH at
                  val st = if isomeric then #stereo at else ChemMol.AtomStereoNone

                  val chiralStr =
                    case st of
                      ChemMol.AtomStereoNone => ""
                    | ChemMol.Allene k => "@AL" ^ Int.toString k
                    | ChemMol.SquarePlanar k => "@SP" ^ Int.toString k
                    | ChemMol.TrigonalBipyramidal k => "@TB" ^ Int.toString k
                    | ChemMol.Octahedral k => "@OH" ^ Int.toString k
                    | ChemMol.TetraCW =>
                        let
                          val pPart = if p >= 0 then [p] else []
                          val hPart = if totH = 1 then [~1] else []
                          val cPart = List.map #1 closes
                          val oPart = List.map #1 opens
                          val chPart = List.map #1 chs
                          val smiLigs0 = pPart @ hPart @ cPart @ oPart @ chPart
                          val smiLigs =
                            if List.length smiLigs0 = 3 then smiLigs0 @ [~1] else smiLigs0
                          val molNbrs = List.map #1 (ChemMol.neighbors (mol, u))
                          val molLigs =
                            if List.length molNbrs = 3 then molNbrs @ [~1] else molNbrs
                          val isCW =
                            if List.length smiLigs = 4 andalso List.length molLigs = 4
                               andalso parityIsOdd (smiLigs, molLigs)
                            then false
                            else true
                        in
                          if isCW then "@@" else "@"
                        end
                    | ChemMol.TetraCCW =>
                        let
                          val pPart = if p >= 0 then [p] else []
                          val hPart = if totH = 1 then [~1] else []
                          val cPart = List.map #1 closes
                          val oPart = List.map #1 opens
                          val chPart = List.map #1 chs
                          val smiLigs0 = pPart @ hPart @ cPart @ oPart @ chPart
                          val smiLigs =
                            if List.length smiLigs0 = 3 then smiLigs0 @ [~1] else smiLigs0
                          val molNbrs = List.map #1 (ChemMol.neighbors (mol, u))
                          val molLigs =
                            if List.length molNbrs = 3 then molNbrs @ [~1] else molNbrs
                          val isCCW =
                            if List.length smiLigs = 4 andalso List.length molLigs = 4
                               andalso parityIsOdd (smiLigs, molLigs)
                            then false
                            else true
                        in
                          if isCCW then "@" else "@@"
                        end

                  val symBase = ChemElement.symbol (#atomicNum at)
                  val symOut =
                    if #aromatic at then String.map Char.toLower symBase
                    else symBase

                  val () =
                    if not brk then CharBuf.pushString (buf, symOut)
                    else
                      (CharBuf.pushChar (buf, #"[");
                       (case #isotope at of
                          NONE => ()
                        | SOME iso => CharBuf.pushString (buf, Int.toString iso));
                       CharBuf.pushString (buf, symOut);
                       CharBuf.pushString (buf, chiralStr);
                       (if totH = 1 then CharBuf.pushChar (buf, #"H")
                        else if totH > 1 then
                          (CharBuf.pushChar (buf, #"H"); CharBuf.pushString (buf, Int.toString totH))
                        else ());
                       (let val q = #formalCharge at
                        in
                          if q = 1 then CharBuf.pushChar (buf, #"+")
                          else if q > 1 then
                            (CharBuf.pushChar (buf, #"+"); CharBuf.pushString (buf, Int.toString q))
                          else if q = ~1 then CharBuf.pushChar (buf, #"-")
                          else if q < ~1 then
                            (CharBuf.pushChar (buf, #"-"); CharBuf.pushString (buf, Int.toString (~q)))
                          else ()
                        end);
                       (case #atomMap at of
                          NONE => ()
                        | SOME am =>
                            (CharBuf.pushChar (buf, #":"); CharBuf.pushString (buf, Int.toString am)));
                       CharBuf.pushChar (buf, #"]"))

                  (* Emit ring closings first, then ring openings *)
                  val () =
                    List.app (fn (v, b) =>
                      let
                        val rn = Array.sub (ringNumOfBond, b)
                      in
                        CharBuf.pushString (buf, formatBondPrefix (u, v, b));
                        CharBuf.pushString (buf, formatRingNum rn);
                        freeRingNum rn
                      end) closes

                  val () =
                    List.app (fn (v, b) =>
                      let
                        val rn = allocRingNum ()
                      in
                        Array.update (ringNumOfBond, b, rn);
                        CharBuf.pushString (buf, formatBondPrefix (u, v, b));
                        CharBuf.pushString (buf, formatRingNum rn)
                      end) opens

                  (* Push children onto emitStack in reverse so first child pops first *)
                  val chActions =
                    case List.rev chs of
                      [] => []
                    | (lastCh, lastB) :: revRest =>
                        let
                          val branchActions =
                            List.foldl (fn ((ch, chB), acc) =>
                              EmitStr "(" :: VisitAtom (ch, SOME chB) :: EmitStr ")" :: acc)
                              [VisitAtom (lastCh, SOME lastB)] revRest
                        in
                          branchActions
                        end
                in
                  emitStack := chActions @ !emitStack
                end

              val () =
                let
                  fun run () =
                    case !emitStack of
                      [] => ()
                    | EmitStr s :: rest =>
                        (emitStack := rest; CharBuf.pushString (buf, s); run ())
                    | VisitAtom (u, bOpt) :: rest =>
                        (emitStack := rest; emitAtom (u, bOpt); run ())
                in
                  run ()
                end
            in
              (CharBuf.toString buf, List.rev (!compOutAtoms))
            end

          val compResults = List.map writeComponent comps
          val orderedComps =
            if canonical then
              ListSort.sort (fn ((s1, _), (s2, _)) => String.compare (s1, s2)) compResults
            else compResults

          val finalOutMap = Array.array (n, 0)
          val cursor = ref 0
          val () =
            List.app (fn (_, atomsInOrder) =>
              List.app (fn origA =>
                (Array.update (finalOutMap, origA, !cursor);
                 cursor := !cursor + 1)) atomsInOrder) orderedComps

          val fullStr = String.concatWith "." (List.map #1 orderedComps)
        in
          (fullStr, finalOutMap)
        end
    end

  fun toSmiles (opts : {isomeric : bool, canonical : bool, kekule : bool}) (mol : ChemMol.t) : string =
    #1 (writeSmilesWithMapping opts mol)

  fun toCanonicalSmiles (mol : ChemMol.t) : string =
    toSmiles {isomeric = true, canonical = true, kekule = false} mol

  fun toCxSmiles (mol : ChemMol.t) : string =
    let
      val (smi, outMap) = writeSmilesWithMapping {isomeric = true, canonical = true, kekule = false} mol
      val sgs = ChemMol.stereoGroups mol
    in
      if List.null sgs then smi
      else
        let
          fun fmtGroup ({kind, atoms} : ChemMol.stereo_group) : string =
            let
              val prefix =
                case kind of
                  ChemMol.StereoAbs => "a:"
                | ChemMol.StereoOr k => "o" ^ Int.toString k ^ ":"
                | ChemMol.StereoAnd k => "&" ^ Int.toString k ^ ":"
              val mapped = ListSort.sort Int.compare
                (List.map (fn a => Array.sub (outMap, a)) atoms)
            in
              prefix ^ String.concatWith "," (List.map Int.toString mapped)
            end
        in
          smi ^ " |" ^ String.concatWith "," (List.map fmtGroup sgs) ^ "|"
        end
    end

  (* ---- SELFIES Encoder & Decoder ---- *)

  val indexAlphabet : string vector = Vector.fromList [
    "[C]", "[Ring1]", "[Ring2]", "[Branch1]", "[=Branch1]", "[#Branch1]",
    "[Branch2]", "[=Branch2]", "[#Branch2]", "[O]", "[N]", "[=N]",
    "[=C]", "[#C]", "[S]", "[P]"
  ]

  fun indexOfSymbol (tok : string) : int =
    let
      val n = Vector.length indexAlphabet
      fun find i =
        if i >= n then 0
        else if Vector.sub (indexAlphabet, i) = tok then i
        else find (i + 1)
    in
      find 0
    end

  fun encodeIndex (valMinus1 : int, numDigits : int) : string list =
    let
      fun loop (k, v, acc) =
        if k <= 0 then acc
        else
          let
            val d = v mod 16
            val sym = Vector.sub (indexAlphabet, d)
          in
            loop (k - 1, v div 16, sym :: acc)
          end
    in
      loop (numDigits, Int.max (0, valMinus1), [])
    end

  fun encodeCount (count : int, tag1 : string, tag2 : string, tag3 : string) : string list =
    if count <= 16 then tag1 :: encodeIndex (count - 1, 1)
    else if count <= 256 then tag2 :: encodeIndex (count - 1, 2)
    else tag3 :: encodeIndex (Int.min (4095, count - 1), 3)

  fun formatSelfiesAtomToken (mol : ChemMol.t, a : int, inBondOpt : int option) : string =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val sym = ChemElement.symbol z
      val q = #formalCharge at
      val iso = #isotope at
      val st = #stereo at
      val bPrefix =
        case inBondOpt of
          NONE => ""
        | SOME b =>
            (case #order (ChemMol.bond (mol, b)) of
               ChemMol.Single => ""
             | ChemMol.Double => "="
             | ChemMol.Triple => "#"
             | ChemMol.Aromatic => ""
             | _ => "")
      val isoStr = case iso of NONE => "" | SOME m => Int.toString m
      val stStr =
        case st of
          ChemMol.TetraCW => "@@"
        | ChemMol.TetraCCW => "@"
        | _ => ""
      val hStr =
        if #explicitH at > 0 then "H" ^ Int.toString (#explicitH at)
        else ""
      val qStr =
        if q > 0 then "+" ^ Int.toString q
        else if q < 0 then "-" ^ Int.toString (~q)
        else ""
    in
      "[" ^ bPrefix ^ isoStr ^ sym ^ stStr ^ hStr ^ qStr ^ "]"
    end

  fun toSelfies (mol0 : ChemMol.t) : string =
    let
      val n0 = ChemMol.atomCount mol0
    in
      if n0 = 0 then ""
      else
        let
          val m0 = ChemMol.bondCount mol0
          fun hasArom b =
            if b >= m0 then false
            else if #order (ChemMol.bond (mol0, b)) = ChemMol.Aromatic then true
            else hasArom (b + 1)
          val mol =
            if hasArom 0 then ChemPerceive.kekulize {clearAromaticFlags = true} mol0
            else mol0
          val n = ChemMol.atomCount mol
          val m = ChemMol.bondCount mol
          val ranks = ChemPerceive.canonicalRanks {breakTies = true, includeStereo = true} mol
          fun atomKey a = Vector.sub (ranks, a)

          val compVis = Array.array (n, false)
          fun collectComp start =
            let
              val q = DynArray.new (16, 0)
              val () = Array.update (compVis, start, true)
              val () = DynArray.push (q, start)
              fun bfs h =
                if h >= DynArray.length q then ()
                else
                  let val u = DynArray.sub (q, h)
                  in
                    List.app (fn (v, _) =>
                      if not (Array.sub (compVis, v)) then
                        (Array.update (compVis, v, true); DynArray.push (q, v))
                      else ()) (ChemMol.neighbors (mol, u));
                    bfs (h + 1)
                  end
            in
              bfs 0;
              DynArray.toList q
            end
          val comps =
            let
              fun scan (a, acc) =
                if a >= n then List.rev acc
                else if Array.sub (compVis, a) then scan (a + 1, acc)
                else scan (a + 1, collectComp a :: acc)
            in
              scan (0, [])
            end

          fun encodeComp compAtoms =
            let
              val root = List.foldl (fn (a, b) => if atomKey a < atomKey b then a else b)
                (hd compAtoms) (tl compAtoms)
              val visited = Array.array (n, false)
              val bondSeen = Array.array (m, false)
              val childrenOf : (int * int) list array = Array.array (n, [])
              val closingsAt : (int * int) list array = Array.array (n, [])
              val sortedNbrs = Array.tabulate (n, fn a =>
                ListSort.sort (fn ((x1, _), (x2, _)) =>
                  Int.compare (atomKey x1, atomKey x2)) (ChemMol.neighbors (mol, a)))

              val () = Array.update (visited, root, true)
              val stk = ref [(root, Array.sub (sortedNbrs, root))]
              val () =
                let
                  fun step () =
                    case !stk of
                      [] => ()
                    | (u, []) :: rest => (stk := rest; step ())
                    | (u, (v, b) :: nr) :: rest =>
                        (stk := (u, nr) :: rest;
                         if Array.sub (bondSeen, b) then step ()
                         else if not (Array.sub (visited, v)) then
                           (Array.update (bondSeen, b, true);
                            Array.update (visited, v, true);
                            Array.update (childrenOf, u, (v, b) :: Array.sub (childrenOf, u));
                            stk := (v, Array.sub (sortedNbrs, v)) :: !stk;
                            step ())
                         else
                           (Array.update (bondSeen, b, true);
                            Array.update (closingsAt, u, (v, b) :: Array.sub (closingsAt, u));
                            step ()))
                in
                  step ();
                  List.app (fn a =>
                    (Array.update (childrenOf, a, List.rev (Array.sub (childrenOf, a)));
                     Array.update (closingsAt, a, List.rev (Array.sub (closingsAt, a))))) compAtoms
                end

              (* Iterative 3-pass emission: O(N) time, zero recursion stack overflow *)
              val atomPos = Array.array (n, 0)
              val atomTok = Array.array (n, "")
              val ringToksArr : string list array = Array.array (n, [])
              val preOrderRev = ref ([] : int list)
              val curAtomSeq = ref 0

              val () =
                let
                  val visitStk = ref [(root, NONE : int option)]
                  fun passA () =
                    case !visitStk of
                      [] => ()
                    | (u, inBOpt) :: rest =>
                        let
                          val () = visitStk := rest
                          val myPos = !curAtomSeq
                          val () = Array.update (atomPos, u, myPos)
                          val () = curAtomSeq := myPos + 1
                          val () = preOrderRev := u :: !preOrderRev
                          val () = Array.update (atomTok, u, formatSelfiesAtomToken (mol, u, inBOpt))
                          val rToks =
                            List.concat (List.map (fn (v, b) =>
                              let
                                val vPos = Array.sub (atomPos, v)
                                val dist = myPos - vPos
                                val (r1, r2, r3) =
                                  case #order (ChemMol.bond (mol, b)) of
                                    ChemMol.Double => ("[=Ring1]", "[=Ring2]", "[=Ring3]")
                                  | ChemMol.Triple => ("[#Ring1]", "[#Ring2]", "[#Ring3]")
                                  | _ => ("[Ring1]", "[Ring2]", "[Ring3]")
                              in
                                if dist >= 1 then encodeCount (dist, r1, r2, r3) else []
                              end) (Array.sub (closingsAt, u)))
                          val () = Array.update (ringToksArr, u, rToks)
                          val chs = Array.sub (childrenOf, u)
                          val pushList =
                            case List.rev chs of
                              [] => []
                            | (lastCh, lastB) :: revRest =>
                                List.foldl (fn ((ch, chB), acc) => (ch, SOME chB) :: acc)
                                  [(lastCh, SOME lastB)] revRest
                        in
                          visitStk := pushList @ !visitStk;
                          passA ()
                        end
                in
                  passA ()
                end

              (* Pass B: bottom-up subtree token lengths in reverse pre-order *)
              val subLen = Array.array (n, 0)
              fun countHdrLen cnt =
                if cnt <= 16 then 2
                else if cnt <= 256 then 3
                else 4
              val () =
                List.app (fn u =>
                  let
                    val base = 1 + List.length (Array.sub (ringToksArr, u))
                    val chLen =
                      case List.rev (Array.sub (childrenOf, u)) of
                        [] => 0
                      | (lastCh, _) :: revRest =>
                          let
                            val brSum =
                              List.foldl (fn ((ch, _), acc) =>
                                let val sl = Array.sub (subLen, ch)
                                in acc + countHdrLen sl + sl
                                end) 0 revRest
                          in
                            brSum + Array.sub (subLen, lastCh)
                          end
                  in
                    Array.update (subLen, u, base + chLen)
                  end) (!preOrderRev)

              (* Pass C: iterative emission into CharBuf *)
              val outBuf = CharBuf.new 64
              datatype emit_item = ENode of int | EStr of string
              val () =
                let
                  val eStk = ref [ENode root]
                  fun passC () =
                    case !eStk of
                      [] => ()
                    | EStr s :: rest =>
                        (eStk := rest; CharBuf.pushString (outBuf, s); passC ())
                    | ENode u :: rest =>
                        let
                          val () = eStk := rest
                          val () = CharBuf.pushString (outBuf, Array.sub (atomTok, u))
                          val () = List.app (fn t => CharBuf.pushString (outBuf, t)) (Array.sub (ringToksArr, u))
                          val chItems =
                            case List.rev (Array.sub (childrenOf, u)) of
                              [] => []
                            | (lastCh, _) :: revRest =>
                                List.foldl (fn ((ch, _), acc) =>
                                  let
                                    val hdr = String.concat (encodeCount (Array.sub (subLen, ch),
                                      "[Branch1]", "[Branch2]", "[Branch3]"))
                                  in
                                    EStr hdr :: ENode ch :: acc
                                  end) [ENode lastCh] revRest
                        in
                          eStk := chItems @ !eStk;
                          passC ()
                        end
                in
                  passC ()
                end
            in
              CharBuf.toString outBuf
            end
        in
          String.concatWith "[.]" (List.map encodeComp comps)
        end
    end

  fun maxSelfiesValence (z : int, q : int) : int =
    let
      val defs = ChemElement.defaultValences z
      val base =
        case List.rev defs of
          v :: _ => v
        | [] => 6
    in
      if z = 0 then 8
      else if z = 6 orelse z = 14 then Int.max (1, base - Int.abs q)
      else if z = 7 orelse z = 15 orelse z = 8 orelse z = 16
              orelse z = 9 orelse z = 17 orelse z = 35 orelse z = 53 then
        Int.max (1, base + q)
      else Int.max (1, base)
    end

  fun tokenizeSelfies (s : string) : string list =
    let
      val len = String.size s
      fun loop (i, acc) =
        if i >= len then List.rev acc
        else
          let val c = String.sub (s, i)
          in
            if isSpace c then loop (i + 1, acc)
            else if c = #"[" then
              let
                fun findClose j =
                  if j >= len then
                    ChemError.fail (ChemError.Syntax, "SELFIES-BRK", "unclosed '[' in SELFIES")
                  else if String.sub (s, j) = #"]" then j
                  else findClose (j + 1)
                val endJ = findClose (i + 1)
              in
                loop (endJ + 1, String.substring (s, i, endJ - i + 1) :: acc)
              end
            else
              ChemError.fail (ChemError.Syntax, "SELFIES-CHAR",
                "unexpected character '" ^ String.str c ^ "' outside '[...]' in SELFIES")
          end
    in
      loop (0, [])
    end

  fun parseSelfiesAtomToken (tok : string)
      : ChemMol.bond_order * ChemMol.atom * int =
    let
      val inner = String.substring (tok, 1, String.size tok - 2)
      val len = String.size inner
      val () =
        if len = 0 then
          ChemError.fail (ChemError.Syntax, "SELFIES-EMPTY-TOK", "empty '[]' token in SELFIES")
        else ()
      val (bOrd, i0) =
        case String.sub (inner, 0) of
          #"=" => (ChemMol.Double, 1)
        | #"#" => (ChemMol.Triple, 1)
        | #"/" => (ChemMol.Single, 1)
        | #"\\" => (ChemMol.Single, 1)
        | _ => (ChemMol.Single, 0)

      fun parseUint (idx, maxD) =
        let
          fun lp (k, d, acc) =
            if k < len andalso d < maxD andalso isDigit (String.sub (inner, k)) then
              lp (k + 1, d + 1, acc * 10 + (Char.ord (String.sub (inner, k)) - Char.ord #"0"))
            else (acc, k)
        in
          lp (idx, 0, 0)
        end

      val (isoOpt, i1) =
        if i0 < len andalso isDigit (String.sub (inner, i0)) then
          let val (v, j) = parseUint (i0, 4)
          in
            if v <= 0 then
              ChemError.fail (ChemError.Syntax, "SELFIES-ISO", "invalid isotope 0 in SELFIES token " ^ tok)
            else (SOME v, j)
          end
        else (NONE, i0)

      val () =
        if i1 >= len then
          ChemError.fail (ChemError.Syntax, "SELFIES-NOELEM", "missing element in SELFIES token " ^ tok)
        else ()
      val c1 = String.sub (inner, i1)
      val (sym, i2) =
        if c1 = #"*" then ("*", i1 + 1)
        else if isUpper c1 then
          if i1 + 1 < len andalso isLower (String.sub (inner, i1 + 1)) then
            let val s2 = String.substring (inner, i1, 2)
            in
              case ChemElement.bySymbol s2 of
                SOME _ => (s2, i1 + 2)
              | NONE => (String.str c1, i1 + 1)
            end
          else (String.str c1, i1 + 1)
        else
          ChemError.fail (ChemError.Syntax, "SELFIES-SYM", "invalid symbol in SELFIES token " ^ tok)

      val elem =
        case ChemElement.bySymbol sym of
          SOME e => e
        | NONE => ChemError.fail (ChemError.Syntax, "SELFIES-ELEM", "unknown element " ^ sym)
      val z = #atomicNum elem

      val (st, i3) =
        if i2 < len andalso String.sub (inner, i2) = #"@" then
          if i2 + 1 < len andalso String.sub (inner, i2 + 1) = #"@" then (ChemMol.TetraCW, i2 + 2)
          else (ChemMol.TetraCCW, i2 + 1)
        else (ChemMol.AtomStereoNone, i2)

      val (expH, i4) =
        if i3 < len andalso String.sub (inner, i3) = #"H" then
          if i3 + 1 < len andalso isDigit (String.sub (inner, i3 + 1)) then
            parseUint (i3 + 1, 2)
          else (1, i3 + 1)
        else (0, i3)

      val (charge, i5) =
        if i4 < len andalso (String.sub (inner, i4) = #"+" orelse String.sub (inner, i4) = #"-") then
          let
            val sgn = if String.sub (inner, i4) = #"+" then 1 else ~1
          in
            if i4 + 1 < len andalso isDigit (String.sub (inner, i4 + 1)) then
              let val (m, j) = parseUint (i4 + 1, 2)
              in (sgn * m, j)
              end
            else (sgn, i4 + 1)
          end
        else (0, i4)
      val () =
        if i5 <> len then
          ChemError.fail (ChemError.Syntax, "SELFIES-TOK", "unexpected trailing characters in SELFIES token " ^ tok)
        else ()

      val maxVal = maxSelfiesValence (z, charge)
      val at = makeAtom (z, charge, isoOpt, expH, 0, false, st, NONE, [])
    in
      (bOrd, at, Int.max (0, maxVal - expH))
    end

  fun fromSelfies (s0 : string) : ChemMol.t =
    let
      val lim = ChemLimits.defaults
      val () = checkInputLimit (lim, s0)
      val s = stripUtf8Bom s0
      val toks = tokenizeSelfies s
    in
      if List.null toks then ChemMol.empty
      else
        let
          val bld = ChemMol.Builder.new ()
          val remCap = DynArray.new (16, 0)
          val atomSeq = DynArray.new (16, 0)
          val adjNbrs : int list DynArray.t = DynArray.new (16, [])
          val maxAtoms = #maxAtoms lim
          val maxBonds = #maxBonds lim
          val bondCnt = ref 0

          fun ordVal ChemMol.Double = 2
            | ordVal ChemMol.Triple = 3
            | ordVal _ = 1

          fun ordFromInt 2 = ChemMol.Double
            | ordFromInt 3 = ChemMol.Triple
            | ordFromInt _ = ChemMol.Single

          fun readIndexVal (ts : string list, k : int) : int * string list =
            let
              fun lp (0, rem, acc) = (acc + 1, rem)
                | lp (j, [], acc) = (acc + 1, [])
                | lp (j, x :: xs, acc) = lp (j - 1, xs, acc * 16 + indexOfSymbol x)
            in
              lp (k, ts, 0)
            end

          fun takeN (ts : string list, n : int) : string list * string list =
            let
              fun lp (0, rem, acc) = (List.rev acc, rem)
                | lp (_, [], acc) = (List.rev acc, [])
                | lp (k, x :: xs, acc) = lp (k - 1, xs, x :: acc)
            in
              lp (n, ts, [])
            end

          fun hasBond (a : int, b : int) : bool =
            List.exists (fn v => v = b) (DynArray.sub (adjNbrs, a))

          fun tryConnect (u : int, v : int, reqOrd : int) : unit =
            if u = v orelse hasBond (u, v) orelse !bondCnt >= maxBonds then ()
            else
              let
                val cU = DynArray.sub (remCap, u)
                val cV = DynArray.sub (remCap, v)
                val useOrd = Int.min (reqOrd, Int.min (cU, cV))
              in
                if useOrd <= 0 then ()
                else
                  (DynArray.update (remCap, u, cU - useOrd);
                   DynArray.update (remCap, v, cV - useOrd);
                   DynArray.update (adjNbrs, u, v :: DynArray.sub (adjNbrs, u));
                   DynArray.update (adjNbrs, v, u :: DynArray.sub (adjNbrs, v));
                   bondCnt := !bondCnt + 1;
                   ignore (ChemMol.Builder.addBond (bld,
                     makeBond (u, v, ordFromInt useOrd, false, ChemMol.DirNone))))
              end

          fun derive (tokens : string list, prevOpt : int option, depth : int) : unit =
            if depth > #maxSmilesBranchDepth lim then
              ChemError.fail (ChemError.LimitExceeded, "SELFIES-DEPTH",
                "SELFIES branch depth exceeds maxSmilesBranchDepth")
            else
              case tokens of
                [] => ()
              | "[.]" :: rest =>
                  derive (rest, NONE, depth)
              | tok :: rest =>
                  if tok = "[Branch1]" orelse tok = "[=Branch1]" orelse tok = "[#Branch1]"
                     orelse tok = "[Branch2]" orelse tok = "[=Branch2]" orelse tok = "[#Branch2]"
                     orelse tok = "[Branch3]" orelse tok = "[=Branch3]" orelse tok = "[#Branch3]"
                  then
                    let
                      val nIdx =
                        if String.isSubstring "Branch1" tok then 1
                        else if String.isSubstring "Branch2" tok then 2
                        else 3
                      val (bLen, afterIdx) = readIndexVal (rest, nIdx)
                      val (subToks, tailToks) = takeN (afterIdx, bLen)
                      val canBranch =
                        case prevOpt of
                          NONE => false
                        | SOME p => DynArray.sub (remCap, p) > 0
                    in
                      if canBranch then derive (subToks, prevOpt, depth + 1) else ();
                      derive (tailToks, prevOpt, depth)
                    end
                  else if tok = "[Ring1]" orelse tok = "[=Ring1]" orelse tok = "[#Ring1]"
                          orelse tok = "[Ring2]" orelse tok = "[=Ring2]" orelse tok = "[#Ring2]"
                          orelse tok = "[Ring3]" orelse tok = "[=Ring3]" orelse tok = "[#Ring3]"
                  then
                    let
                      val nIdx =
                        if String.isSubstring "Ring1" tok then 1
                        else if String.isSubstring "Ring2" tok then 2
                        else 3
                      val reqOrd =
                        if String.isPrefix "[=" tok then 2
                        else if String.isPrefix "[#" tok then 3
                        else 1
                      val (dist, afterIdx) = readIndexVal (rest, nIdx)
                      val seqLen = DynArray.length atomSeq
                    in
                      (case prevOpt of
                         SOME u =>
                           let
                             val idxU = seqLen - 1
                             val idxV = idxU - dist
                           in
                             if idxV >= 0 andalso idxV < seqLen then
                               tryConnect (u, DynArray.sub (atomSeq, idxV), reqOrd)
                             else ()
                           end
                       | NONE => ());
                      derive (afterIdx, prevOpt, depth)
                    end
                  else
                    let
                      val (bOrd, at, cap) = parseSelfiesAtomToken tok
                      val reqOrd = ordVal bOrd
                    in
                      case prevOpt of
                        NONE =>
                          if DynArray.length atomSeq >= maxAtoms then
                            ChemError.fail (ChemError.LimitExceeded, "SELFIES-ATOMS",
                              "SELFIES atom count exceeds maxAtoms")
                          else
                            let
                              val u = ChemMol.Builder.addAtom (bld, at)
                            in
                              DynArray.push (remCap, cap);
                              DynArray.push (atomSeq, u);
                              DynArray.push (adjNbrs, []);
                              derive (rest, SOME u, depth)
                            end
                      | SOME p =>
                          let
                            val cP = DynArray.sub (remCap, p)
                            val useOrd = Int.min (reqOrd, Int.min (cP, cap))
                          in
                            if useOrd <= 0 then ()
                            else if DynArray.length atomSeq >= maxAtoms then
                              ChemError.fail (ChemError.LimitExceeded, "SELFIES-ATOMS",
                                "SELFIES atom count exceeds maxAtoms")
                            else
                              let
                                val u = ChemMol.Builder.addAtom (bld, at)
                              in
                                DynArray.push (remCap, cap);
                                DynArray.push (atomSeq, u);
                                DynArray.push (adjNbrs, []);
                                tryConnect (p, u, useOrd);
                                derive (rest, SOME u, depth)
                              end
                          end
                    end

          val () = derive (toks, NONE, 0)
          val rawMol = ChemMol.Builder.freeze bld
        in
          ChemPerceive.sanitize ChemPerceive.defaultOptions rawMol
        end
    end
end
