(* Daylight SMARTS parser, VF2 stereo-aware substructure matcher, molecular
   graph isomorphism, and state-bounded Maximum Common Substructure.

   Implements: CHEM_SMARTS *)
structure ChemSmarts :> CHEM_SMARTS =
struct
  datatype mcs_atom_compare =
      McsAtomExact
    | McsAtomAny
    | McsAtomElements

  datatype mcs_bond_compare =
      McsBondOrderExact
    | McsBondAny
    | McsBondOrderRelaxed

  type mcs_options = {
    atomCompare : mcs_atom_compare,
    bondCompare : mcs_bond_compare,
    ringMatchesRingOnly : bool,
    completeRingsOnly : bool,
    limits : ChemLimits.limits
  }

  (* ---- SMARTS AST & Compiled Pattern ---- *)

  datatype bond_expr =
      BondTrue
    | BondOrder of ChemMol.bond_order
    | BondInRing
    | BondDir of ChemMol.bond_dir * bool
    | BondNot of bond_expr
    | BondAnd of bond_expr * bond_expr
    | BondOr of bond_expr * bond_expr

  type query_bond = {
    id : int,
    src : int,
    dst : int,
    expr : bond_expr,
    dirSpec : (ChemMol.bond_dir * bool) option,
    isDouble : bool
  }

  type dir_double_bond = {
    qBond : int,
    u : int,
    v : int,
    s1 : int,
    s2 : int,
    expectCis : bool,
    allowUnspec : bool
  }

  datatype atom_expr =
      AtomTrue
    | AtomWildcard
    | AtomAromatic
    | AtomAliphatic
    | AtomElem of int * bool option
    | AtomDegree of int
    | AtomTotalConn of int
    | AtomTotalH of int
    | AtomImplicitH of int option
    | AtomValence of int
    | AtomRingCount of int option
    | AtomRingSize of int option
    | AtomRingBonds of int option
    | AtomCharge of int
    | AtomIsotope of int
    | AtomChirality of ChemMol.atom_stereo * bool
    | AtomRecursive of compiled_pattern
    | AtomNot of atom_expr
    | AtomAnd of atom_expr * atom_expr
    | AtomOr of atom_expr * atom_expr

  withtype compiled_pattern = {
    atoms : {
      id : int,
      expr : atom_expr,
      atomMap : int option,
      compGroup : int option,
      ligOrder : int list,
      hasAnyChirality : bool,
      hasBracketH1 : bool,
      hasIncoming : bool
    } vector,
    bonds : query_bond vector,
    adj : (int * int) list vector,
    csr : GraphCsr.t,
    dirDoubleBonds : dir_double_bond list,
    hasCompGroups : bool,
    numCompGroups : int,
    hasStereo : bool
  }

  type query_atom = {
    id : int,
    expr : atom_expr,
    atomMap : int option,
    compGroup : int option,
    ligOrder : int list,
    hasAnyChirality : bool,
    hasBracketH1 : bool,
    hasIncoming : bool
  }

  type pattern = {
    raw : string,
    limits : ChemLimits.limits,
    compiled : compiled_pattern
  }

  (* ---- Small Helpers ---- *)

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"
  fun isUpper (c : char) : bool = c >= #"A" andalso c <= #"Z"
  fun isLower (c : char) : bool = c >= #"a" andalso c <= #"z"
  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun trimSpace (s : string) : string =
    let
      val len = String.size s
      fun left i =
        if i < len andalso isSpace (String.sub (s, i)) then left (i + 1) else i
      fun right i =
        if i > 0 andalso isSpace (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right len
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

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

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  (* ---- SMARTS Parser & Compiler ---- *)

  val implicitSmartsBond : bond_expr =
    BondOr (BondOrder ChemMol.Single, BondOrder ChemMol.Aromatic)

  fun exprContainsChirality (e : atom_expr) : bool =
    case e of
      AtomChirality _ => true
    | AtomNot a => exprContainsChirality a
    | AtomAnd (a, b) => exprContainsChirality a orelse exprContainsChirality b
    | AtomOr (a, b) => exprContainsChirality a orelse exprContainsChirality b
    | _ => false

  fun exprHasH1 (e : atom_expr) : bool =
    case e of
      AtomTotalH 1 => true
    | AtomImplicitH (SOME 1) => true
    | AtomAnd (a, b) => exprHasH1 a orelse exprHasH1 b
    | _ => false

  fun bondExprIsDouble (e : bond_expr) : bool =
    case e of
      BondOrder ChemMol.Double => true
    | BondAnd (a, b) => bondExprIsDouble a orelse bondExprIsDouble b
    | _ => false

  fun bondExprDirSpec (e : bond_expr) : (ChemMol.bond_dir * bool) option =
    case e of
      BondDir p => SOME p
    | BondAnd (a, b) =>
        (case bondExprDirSpec a of
           SOME p => SOME p
         | NONE => bondExprDirSpec b)
    | _ => NONE

  fun isBondStartChar (c : char) : bool =
    c = #"-" orelse c = #"=" orelse c = #"#" orelse c = #"$"
    orelse c = #":" orelse c = #"~" orelse c = #"@" orelse c = #"/"
    orelse c = #"\\" orelse c = #"!"

  fun compileCore (lim : ChemLimits.limits, recDepth : int, rawStr : string) : compiled_pattern =
    let
      val () =
        if IntInf.> (IntInf.fromInt (String.size rawStr), #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "SMARTS-INPUT-BYTES",
            "SMARTS input exceeds maxInputBytes")
        else ()
      val s = trimSpace rawStr
      val nLen = String.size s
      val () =
        if nLen = 0 then
          ChemError.fail (ChemError.Syntax, "SMARTS-EMPTY", "empty SMARTS pattern")
        else ()

      val maxAtoms = #maxAtoms lim
      val maxBonds = #maxBonds lim
      val maxDepth = #maxSmilesBranchDepth lim
      val maxRecDepth = #maxRecursiveSmartsDepth lim

      val atomExprs : atom_expr DynArray.t = DynArray.new (16, AtomTrue)
      val atomMaps : int option DynArray.t = DynArray.new (16, NONE)
      val atomCompGrps : int option DynArray.t = DynArray.new (16, NONE)
      val ligOrders : int list DynArray.t = DynArray.new (16, [])
      val hasH1Flags : bool DynArray.t = DynArray.new (16, false)
      val hasInFlags : bool DynArray.t = DynArray.new (16, false)

      val bondList : (int * int * bond_expr * (ChemMol.bond_dir * bool) option) DynArray.t =
        DynArray.new (16, (0, 0, BondTrue, NONE))
      val adjPairs : IntSet.set DynArray.t = DynArray.new (16, IntSet.empty)

      val nextSlotId = ref 100
      val slotToNbr : int IntMap.map ref = ref IntMap.empty

      fun appendLig (a : int, item : int) : unit =
        DynArray.update (ligOrders, a, DynArray.sub (ligOrders, a) @ [item])

      fun addAtom (expr : atom_expr, amap : int option, grp : int option, h1 : bool, hasIn : bool) : int =
        let val id = DynArray.length atomExprs
        in
          if id >= maxAtoms then
            ChemError.fail (ChemError.LimitExceeded, "SMARTS-MAX-ATOMS",
              "SMARTS atom count exceeds maxAtoms " ^ Int.toString maxAtoms)
          else
            (DynArray.push (atomExprs, expr);
             DynArray.push (atomMaps, amap);
             DynArray.push (atomCompGrps, grp);
             DynArray.push (ligOrders, []);
             DynArray.push (hasH1Flags, h1);
             DynArray.push (hasInFlags, hasIn);
             DynArray.push (adjPairs, IntSet.empty);
             id)
        end

      fun addBond (u : int, v : int, expr : bond_expr, dirFromU : bool) : unit =
        if u = v then
          ChemError.fail (ChemError.Syntax, "SMARTS-SELF-LOOP", "self-loop bond in SMARTS")
        else if IntSet.member (DynArray.sub (adjPairs, u), v) then
          ChemError.fail (ChemError.Syntax, "SMARTS-PARALLEL-BOND",
            "parallel bond between query atoms in SMARTS")
        else if DynArray.length bondList >= maxBonds then
          ChemError.fail (ChemError.LimitExceeded, "SMARTS-MAX-BONDS",
            "SMARTS bond count exceeds maxBonds " ^ Int.toString maxBonds)
        else
          let
            val dSpec =
              case bondExprDirSpec expr of
                NONE => NONE
              | SOME (d, q) => SOME (if dirFromU then d else flipDir d, q)
            val (sAtom, dAtom) = if dirFromU then (u, v) else (v, u)
            val dSpecStored = bondExprDirSpec expr
          in
            DynArray.update (adjPairs, u, IntSet.add (DynArray.sub (adjPairs, u), v));
            DynArray.update (adjPairs, v, IntSet.add (DynArray.sub (adjPairs, v), u));
            ignore dSpec;
            DynArray.push (bondList, (sAtom, dAtom, expr, dSpecStored))
          end

      fun parseUint (idx : int, maxDigits : int) : int * int =
        let
          fun loop (i, k, acc) =
            if i < nLen andalso k < maxDigits andalso isDigit (String.sub (s, i)) then
              let val d = Char.ord (String.sub (s, i)) - Char.ord #"0"
              in
                if acc > 100000000 then
                  ChemError.fail (ChemError.Syntax, "SMARTS-INT", "integer overflow in SMARTS")
                else loop (i + 1, k + 1, acc * 10 + d)
              end
            else (acc, i)
        in
          loop (idx, 0, 0)
        end

      fun parseOptCount (idx : int, defaultVal : int) : int * int =
        if idx < nLen andalso isDigit (String.sub (s, idx)) then parseUint (idx, 4)
        else (defaultVal, idx)

      fun parseOptCountOpt (idx : int) : int option * int =
        if idx < nLen andalso isDigit (String.sub (s, idx)) then
          let val (v, j) = parseUint (idx, 4)
          in (SOME v, j)
          end
        else (NONE, idx)

      (* Scan matching ')' for $(...) starting at idx pointing right after "$(" *)
      fun findRecursiveEnd (idx : int) : int =
        let
          fun scan (i : int, parenDepth : int, inBrk : bool, brkStack : bool list) : int =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "SMARTS-REC-UNCLOSED",
                "unclosed '$(' in SMARTS")
            else
              let val c = String.sub (s, i)
              in
                if inBrk then
                  if c = #"$" andalso i + 1 < nLen andalso String.sub (s, i + 1) = #"(" then
                    scan (i + 2, parenDepth + 1, false, true :: brkStack)
                  else if c = #"]" then
                    scan (i + 1, parenDepth, false, brkStack)
                  else
                    scan (i + 1, parenDepth, true, brkStack)
                else
                  if c = #"[" then scan (i + 1, parenDepth, true, brkStack)
                  else if c = #"(" then scan (i + 1, parenDepth + 1, false, false :: brkStack)
                  else if c = #")" then
                    if parenDepth = 1 then i
                    else
                      (case brkStack of
                         wasInBrk :: rest => scan (i + 1, parenDepth - 1, wasInBrk, rest)
                       | [] => scan (i + 1, parenDepth - 1, false, []))
                  else scan (i + 1, parenDepth, false, brkStack)
              end
        in
          scan (idx, 1, false, [])
        end

      (* Parse atom expression inside [...] starting after '[' *)
      fun parseBracketAtom (startIdx : int) : atom_expr * int option * int =
        let
          fun isEndOfAtomExpr (i : int) : bool =
            if i >= nLen then true
            else
              let val c = String.sub (s, i)
              in c = #"]" orelse c = #":" orelse c = #";" orelse c = #","
              end

          fun parseAtomPrimary (i : int) : atom_expr * int =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "SMARTS-BRK-EOF", "unclosed '[' in SMARTS")
            else
              let val c = String.sub (s, i)
              in
                if c = #"*" then (AtomWildcard, i + 1)
                else if c = #"#" then
                  if i + 1 < nLen andalso isDigit (String.sub (s, i + 1)) then
                    let val (z, j) = parseUint (i + 1, 3)
                    in
                      if z < 0 orelse z > ChemElement.maxAtomicNum then
                        ChemError.fail (ChemError.Valence, "SMARTS-Z",
                          "atomic number out of range: " ^ Int.toString z)
                      else (AtomElem (z, NONE), j)
                    end
                  else ChemError.fail (ChemError.Syntax, "SMARTS-HASH", "expected atomic number after '#'")
                else if c = #"$" then
                  if i + 1 >= nLen orelse String.sub (s, i + 1) <> #"(" then
                    ChemError.fail (ChemError.Syntax, "SMARTS-DOLLAR", "expected '(' after '$'")
                  else
                    let
                      val () =
                        if recDepth + 1 > maxRecDepth then
                          ChemError.fail (ChemError.LimitExceeded, "SMARTS-REC-DEPTH",
                            "recursive SMARTS depth exceeds maxRecursiveSmartsDepth "
                            ^ Int.toString maxRecDepth)
                        else ()
                      val endJ = findRecursiveEnd (i + 2)
                      val inner = String.substring (s, i + 2, endJ - (i + 2))
                      val subPat = compileCore (lim, recDepth + 1, inner)
                    in
                      (AtomRecursive subPat, endJ + 1)
                    end
                else if c = #"+" then
                  if i + 1 < nLen andalso isDigit (String.sub (s, i + 1)) then
                    let val (q, j) = parseUint (i + 1, 2)
                    in (AtomCharge q, j)
                    end
                  else
                    let
                      fun countP (j, acc) =
                        if j < nLen andalso String.sub (s, j) = #"+" andalso acc < 16 then
                          countP (j + 1, acc + 1)
                        else (acc, j)
                      val (q, j) = countP (i, 0)
                    in (AtomCharge q, j)
                    end
                else if c = #"-" then
                  if i + 1 < nLen andalso isDigit (String.sub (s, i + 1)) then
                    let val (q, j) = parseUint (i + 1, 2)
                    in (AtomCharge (~q), j)
                    end
                  else
                    let
                      fun countM (j, acc) =
                        if j < nLen andalso String.sub (s, j) = #"-" andalso acc < 16 then
                          countM (j + 1, acc + 1)
                        else (acc, j)
                      val (q, j) = countM (i, 0)
                    in (AtomCharge (~q), j)
                    end
                else if c = #"@" then
                  let
                    val (st, j0) =
                      if i + 1 < nLen andalso String.sub (s, i + 1) = #"@" then
                        (ChemMol.TetraCW, i + 2)
                      else if i + 3 < nLen andalso String.substring (s, i + 1, 2) = "TH" then
                        let val (n, j) = parseUint (i + 3, 2)
                        in
                          if n = 1 then (ChemMol.TetraCCW, j)
                          else if n = 2 then (ChemMol.TetraCW, j)
                          else ChemError.fail (ChemError.Stereo, "SMARTS-TH", "invalid @TH index")
                        end
                      else (ChemMol.TetraCCW, i + 1)
                    val (allowU, j1) =
                      if j0 < nLen andalso String.sub (s, j0) = #"?" then (true, j0 + 1)
                      else (false, j0)
                  in
                    (AtomChirality (st, allowU), j1)
                  end
                else if isDigit c then
                  let
                    val (m, j) = parseUint (i, 4)
                  in
                    (* Handle [2H], [3H] deuterium/tritium shorthand when H has no count/lowercase *)
                    if j < nLen andalso String.sub (s, j) = #"H"
                       andalso (j + 1 >= nLen
                                orelse (not (isLower (String.sub (s, j + 1)))
                                        andalso not (isDigit (String.sub (s, j + 1)))))
                    then
                      (AtomAnd (AtomIsotope m, AtomElem (1, SOME false)), j + 1)
                    else
                      (AtomIsotope m, j)
                  end
                else if isUpper c then
                  let
                    val twoOpt =
                      if i + 1 < nLen andalso isLower (String.sub (s, i + 1)) then
                        ChemElement.bySymbol (String.substring (s, i, 2))
                      else NONE
                  in
                    case twoOpt of
                      SOME elem => (AtomElem (#atomicNum elem, SOME false), i + 2)
                    | NONE =>
                        (case c of
                           #"A" => (AtomAliphatic, i + 1)
                         | #"D" =>
                             let val (d, j) = parseOptCount (i + 1, 1)
                             in (AtomDegree d, j)
                             end
                         | #"H" =>
                             let val (h, j) = parseOptCount (i + 1, 1)
                             in (AtomTotalH h, j)
                             end
                         | #"R" =>
                             let val (ro, j) = parseOptCountOpt (i + 1)
                             in (AtomRingCount ro, j)
                             end
                         | #"X" =>
                             let val (x, j) = parseOptCount (i + 1, 1)
                             in (AtomTotalConn x, j)
                             end
                         | _ =>
                             (case ChemElement.bySymbol (String.str c) of
                                SOME elem => (AtomElem (#atomicNum elem, SOME false), i + 1)
                              | NONE =>
                                  ChemError.fail (ChemError.Syntax, "SMARTS-ATOM-PRIM",
                                    "unknown atom primitive '" ^ String.str c ^ "' in SMARTS")))
                  end
                else if isLower c then
                  (case c of
                     #"a" =>
                       if i + 1 < nLen andalso String.sub (s, i + 1) = #"s" then
                         (AtomElem (33, SOME true), i + 2)
                       else (AtomAromatic, i + 1)
                   | #"s" =>
                       if i + 1 < nLen andalso String.sub (s, i + 1) = #"e" then
                         (AtomElem (34, SOME true), i + 2)
                       else (AtomElem (16, SOME true), i + 1)
                   | #"b" => (AtomElem (5, SOME true), i + 1)
                   | #"c" => (AtomElem (6, SOME true), i + 1)
                   | #"n" => (AtomElem (7, SOME true), i + 1)
                   | #"o" => (AtomElem (8, SOME true), i + 1)
                   | #"p" => (AtomElem (15, SOME true), i + 1)
                   | #"h" =>
                       let val (ho, j) = parseOptCountOpt (i + 1)
                       in (AtomImplicitH ho, j)
                       end
                   | #"r" =>
                       let val (ro, j) = parseOptCountOpt (i + 1)
                       in (AtomRingSize ro, j)
                       end
                   | #"v" =>
                       let val (v, j) = parseOptCount (i + 1, 1)
                       in (AtomValence v, j)
                       end
                   | #"x" =>
                       let val (xo, j) = parseOptCountOpt (i + 1)
                       in (AtomRingBonds xo, j)
                       end
                   | _ =>
                       ChemError.fail (ChemError.Syntax, "SMARTS-LOWER-PRIM",
                         "unknown lowercase atom primitive '" ^ String.str c ^ "' in SMARTS"))
                else
                  ChemError.fail (ChemError.Syntax, "SMARTS-BRK-TOK",
                    "unexpected character '" ^ String.str c ^ "' in SMARTS bracket atom")
              end

          and parseAtomUnary (i : int) : atom_expr * int =
            let
              fun countNots (j, neg) =
                if j < nLen andalso String.sub (s, j) = #"!" then
                  countNots (j + 1, not neg)
                else (j, neg)
              val (j0, neg) = countNots (i, false)
              val (e, j1) = parseAtomPrimary j0
            in
              if neg then (AtomNot e, j1) else (e, j1)
            end

          and parseAtomAnd (i : int) : atom_expr * int =
            let
              val (first, i1) = parseAtomUnary i
              fun loop (acc, j) =
                if j >= nLen orelse isEndOfAtomExpr j then (acc, j)
                else if String.sub (s, j) = #"&" then
                  let val (rhs, k) = parseAtomUnary (j + 1)
                  in loop (AtomAnd (acc, rhs), k)
                  end
                else
                  (* Implicit high-precedence AND between adjacent atom primitives *)
                  let val (rhs, k) = parseAtomUnary j
                  in loop (AtomAnd (acc, rhs), k)
                  end
            in
              loop (first, i1)
            end

          and parseAtomOr (i : int) : atom_expr * int =
            let
              val (first, i1) = parseAtomAnd i
              fun loop (acc, j) =
                if j < nLen andalso String.sub (s, j) = #"," then
                  let val (rhs, k) = parseAtomAnd (j + 1)
                  in loop (AtomOr (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end

          and parseAtomSemi (i : int) : atom_expr * int =
            let
              val (first, i1) = parseAtomOr i
              fun loop (acc, j) =
                if j < nLen andalso String.sub (s, j) = #";" then
                  let val (rhs, k) = parseAtomOr (j + 1)
                  in loop (AtomAnd (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end

          val () =
            if startIdx >= nLen orelse String.sub (s, startIdx) = #"]" then
              ChemError.fail (ChemError.Syntax, "SMARTS-EMPTY-BRK", "empty '[]' in SMARTS")
            else ()
          val (expr, iAfterExpr) = parseAtomSemi startIdx
          val (amapOpt, iAfterMap) =
            if iAfterExpr < nLen andalso String.sub (s, iAfterExpr) = #":" then
              if iAfterExpr + 1 < nLen andalso isDigit (String.sub (s, iAfterExpr + 1)) then
                let val (m, j) = parseUint (iAfterExpr + 1, 8)
                in (SOME m, j)
                end
              else ChemError.fail (ChemError.Syntax, "SMARTS-AMAP", "expected digit after ':'")
            else (NONE, iAfterExpr)
          val () =
            if iAfterMap >= nLen orelse String.sub (s, iAfterMap) <> #"]" then
              ChemError.fail (ChemError.Syntax, "SMARTS-BRK-CLOSE",
                "expected ']' closing bracket atom at index " ^ Int.toString iAfterMap)
            else ()
        in
          (expr, amapOpt, iAfterMap + 1)
        end

      fun parseOrganicAtom (i : int) : atom_expr * int =
        let val c = String.sub (s, i)
        in
          if c = #"*" then (AtomWildcard, i + 1)
          else if c = #"C" then
            if i + 1 < nLen andalso String.sub (s, i + 1) = #"l" then
              (AtomElem (17, SOME false), i + 2)
            else (AtomElem (6, SOME false), i + 1)
          else if c = #"B" then
            if i + 1 < nLen andalso String.sub (s, i + 1) = #"r" then
              (AtomElem (35, SOME false), i + 2)
            else (AtomElem (5, SOME false), i + 1)
          else
            case c of
              #"A" => (AtomAliphatic, i + 1)
            | #"a" => (AtomAromatic, i + 1)
            | #"N" => (AtomElem (7, SOME false), i + 1)
            | #"O" => (AtomElem (8, SOME false), i + 1)
            | #"P" => (AtomElem (15, SOME false), i + 1)
            | #"S" => (AtomElem (16, SOME false), i + 1)
            | #"F" => (AtomElem (9, SOME false), i + 1)
            | #"I" => (AtomElem (53, SOME false), i + 1)
            | #"b" => (AtomElem (5, SOME true), i + 1)
            | #"c" => (AtomElem (6, SOME true), i + 1)
            | #"n" => (AtomElem (7, SOME true), i + 1)
            | #"o" => (AtomElem (8, SOME true), i + 1)
            | #"p" => (AtomElem (15, SOME true), i + 1)
            | #"s" => (AtomElem (16, SOME true), i + 1)
            | _ =>
                ChemError.fail (ChemError.Syntax, "SMARTS-CHAR",
                  "unexpected character '" ^ String.str c ^ "' at index " ^ Int.toString i)
        end

      (* Parse bond expression starting at index i (where isBondStartChar (sub(s, i)) is true) *)
      fun parseBondExpr (startIdx : int) : bond_expr * int =
        let
          fun parseBondPrimary (i : int) : bond_expr * int =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "SMARTS-BOND-EOF", "dangling bond at end of SMARTS")
            else
              case String.sub (s, i) of
                #"-" => (BondOrder ChemMol.Single, i + 1)
              | #"=" => (BondOrder ChemMol.Double, i + 1)
              | #"#" => (BondOrder ChemMol.Triple, i + 1)
              | #"$" => (BondOrder ChemMol.Quadruple, i + 1)
              | #":" => (BondOrder ChemMol.Aromatic, i + 1)
              | #"~" => (BondOrder ChemMol.BondAny, i + 1)
              | #"@" => (BondInRing, i + 1)
              | #"/" =>
                  if i + 1 < nLen andalso String.sub (s, i + 1) = #"?" then
                    (BondDir (ChemMol.DirUp, true), i + 2)
                  else (BondDir (ChemMol.DirUp, false), i + 1)
              | #"\\" =>
                  if i + 1 < nLen andalso String.sub (s, i + 1) = #"?" then
                    (BondDir (ChemMol.DirDown, true), i + 2)
                  else (BondDir (ChemMol.DirDown, false), i + 1)
              | c =>
                  ChemError.fail (ChemError.Syntax, "SMARTS-BOND-TOK",
                    "unexpected character '" ^ String.str c ^ "' in SMARTS bond")

          and parseBondUnary (i : int) : bond_expr * int =
            let
              fun countNots (j, neg) =
                if j < nLen andalso String.sub (s, j) = #"!" then
                  countNots (j + 1, not neg)
                else (j, neg)
              val (j0, neg) = countNots (i, false)
              val (e, j1) = parseBondPrimary j0
            in
              if neg then (BondNot e, j1) else (e, j1)
            end

          and parseBondAnd (i : int) : bond_expr * int =
            let
              val (first, i1) = parseBondUnary i
              fun loop (acc, j) =
                if j >= nLen then (acc, j)
                else if String.sub (s, j) = #"&" then
                  let val (rhs, k) = parseBondUnary (j + 1)
                  in loop (BondAnd (acc, rhs), k)
                  end
                else if isBondStartChar (String.sub (s, j)) then
                  let val (rhs, k) = parseBondUnary j
                  in loop (BondAnd (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end

          and parseBondOr (i : int) : bond_expr * int =
            let
              val (first, i1) = parseBondAnd i
              fun loop (acc, j) =
                if j < nLen andalso String.sub (s, j) = #"," then
                  let val (rhs, k) = parseBondAnd (j + 1)
                  in loop (BondOr (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end

          and parseBondSemi (i : int) : bond_expr * int =
            let
              val (first, i1) = parseBondOr i
              fun loop (acc, j) =
                if j < nLen andalso String.sub (s, j) = #";" then
                  let val (rhs, k) = parseBondOr (j + 1)
                  in loop (BondAnd (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end
        in
          parseBondSemi startIdx
        end

      type ring_open = {atom : int, slotId : int, bondOpt : bond_expr option}
      val ringMap : ring_open IntMap.map ref = ref IntMap.empty
      val nextGroupId = ref 0

      (* Parse a chain/component from index i until EOF or closing ')' at branchDepth=0 (when inGroup) *)
      fun parseSegment (startI : int, inGroup : bool, grpOpt : int option) : int =
        let
          val branchStack : int option list ref = ref []

          fun loop (i : int, currAtom : int option, pendingBond : bond_expr option) : int =
            if i >= nLen then
              if inGroup then
                ChemError.fail (ChemError.Syntax, "SMARTS-GROUP-EOF",
                  "unclosed component grouping '(' in SMARTS")
              else if not (List.null (!branchStack)) then
                ChemError.fail (ChemError.Syntax, "SMARTS-BRANCH-EOF",
                  "unclosed '(' in SMARTS")
              else if isSome pendingBond then
                ChemError.fail (ChemError.Syntax, "SMARTS-TRAILING-BOND",
                  "dangling bond at end of SMARTS")
              else i
            else
              let val c = String.sub (s, i)
              in
                if c = #"(" then
                  if not (isSome currAtom) orelse isSome pendingBond then
                    ChemError.fail (ChemError.Syntax, "SMARTS-LPAREN",
                      "unexpected '(' at index " ^ Int.toString i)
                  else
                    let val depth = List.length (!branchStack) + 1
                    in
                      if depth > maxDepth then
                        ChemError.fail (ChemError.LimitExceeded, "SMARTS-BRANCH-DEPTH",
                          "SMARTS branch depth exceeds maxSmilesBranchDepth " ^ Int.toString maxDepth)
                      else
                        (branchStack := currAtom :: !branchStack;
                         loop (i + 1, currAtom, NONE))
                    end
                else if c = #")" then
                  if isSome pendingBond then
                    ChemError.fail (ChemError.Syntax, "SMARTS-BOND-RPAREN",
                      "dangling bond before ')' at index " ^ Int.toString i)
                  else
                    (case !branchStack of
                       [] =>
                         if inGroup then
                           if not (isSome currAtom) then
                             ChemError.fail (ChemError.Syntax, "SMARTS-EMPTY-GROUP",
                               "empty component grouping '()' in SMARTS")
                           else i + 1
                         else
                           ChemError.fail (ChemError.Syntax, "SMARTS-RPAREN",
                             "unmatched ')' at index " ^ Int.toString i)
                     | saved :: rest =>
                         (branchStack := rest;
                          loop (i + 1, saved, NONE)))
                else if c = #"." then
                  if isSome pendingBond orelse not (isSome currAtom) orelse not (List.null (!branchStack)) then
                    ChemError.fail (ChemError.Syntax, "SMARTS-DOT",
                      "invalid '.' separator at index " ^ Int.toString i)
                  else if inGroup then
                    loop (i + 1, NONE, NONE)
                  else
                    i (* return to top-level to handle next component or group *)
                else if isDigit c orelse c = #"%" then
                  (case currAtom of
                     NONE =>
                       ChemError.fail (ChemError.Syntax, "SMARTS-RING-NOATOM",
                         "ring closure without preceding atom at index " ^ Int.toString i)
                   | SOME u =>
                       let
                         val (rNum, nextI) =
                           if isDigit c then (Char.ord c - Char.ord #"0", i + 1)
                           else if i + 1 < nLen andalso String.sub (s, i + 1) = #"(" then
                             let val (num, j) = parseUint (i + 2, 6)
                             in
                               if j = i + 2 orelse j >= nLen orelse String.sub (s, j) <> #")" then
                                 ChemError.fail (ChemError.Syntax, "SMARTS-RING-PAREN",
                                   "malformed %(...) ring closure at index " ^ Int.toString i)
                               else (num, j + 1)
                             end
                           else if i + 2 < nLen andalso isDigit (String.sub (s, i + 1))
                                   andalso isDigit (String.sub (s, i + 2)) then
                             let
                               val d1 = Char.ord (String.sub (s, i + 1)) - Char.ord #"0"
                               val d2 = Char.ord (String.sub (s, i + 2)) - Char.ord #"0"
                             in
                               (d1 * 10 + d2, i + 3)
                             end
                           else
                             ChemError.fail (ChemError.Syntax, "SMARTS-RING-PCT",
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
                                bondOpt = pendingBond
                              });
                              loop (nextI, SOME u, NONE))
                         | SOME openEnt =>
                             let
                               val v = #atom openEnt
                               val (bExpr, dirFromOpen) =
                                 case (#bondOpt openEnt, pendingBond) of
                                   (NONE, NONE) => (implicitSmartsBond, true)
                                 | (SOME e, NONE) => (e, true)
                                 | (NONE, SOME e) => (e, false)
                                 | (SOME e1, SOME e2) =>
                                     (case (bondExprDirSpec e1, bondExprDirSpec e2) of
                                        (SOME (d1, q1), SOME (d2, q2)) =>
                                          if d1 = flipDir d2 andalso q1 = q2 then (e1, true)
                                          else ChemError.fail (ChemError.Stereo, "SMARTS-RING-DIR",
                                            "conflicting directional ring closure " ^ Int.toString rNum)
                                      | _ =>
                                          if e1 = e2 then (e1, true)
                                          else ChemError.fail (ChemError.Syntax, "SMARTS-RING-BOND",
                                            "conflicting bond expressions on ring closure " ^ Int.toString rNum))
                             in
                               ringMap := IntMap.remove (!ringMap, rNum);
                               slotToNbr := IntMap.insert (!slotToNbr, #slotId openEnt, u);
                               slotToNbr := IntMap.insert (!slotToNbr, slot, v);
                               if dirFromOpen then addBond (v, u, bExpr, true)
                               else addBond (u, v, bExpr, true);
                               loop (nextI, SOME u, NONE)
                             end
                       end)
                else if isBondStartChar c then
                  if isSome pendingBond orelse not (isSome currAtom) then
                    ChemError.fail (ChemError.Syntax, "SMARTS-BOND-POS",
                      "unexpected bond symbol at index " ^ Int.toString i)
                  else
                    let val (bExpr, nextI) = parseBondExpr i
                    in loop (nextI, currAtom, SOME bExpr)
                    end
                else
                  let
                    val (aExpr, amapOpt, nextI) =
                      if c = #"[" then parseBracketAtom (i + 1)
                      else
                        let val (ae, j) = parseOrganicAtom i
                        in (ae, NONE, j)
                        end
                    val hasCh = exprContainsChirality aExpr
                    val hasH1 = exprHasH1 aExpr
                    val u = addAtom (aExpr, amapOpt, grpOpt, hasH1, isSome currAtom)
                    val () =
                      case currAtom of
                        NONE => ()
                      | SOME prev =>
                          let
                            val bExpr =
                              case pendingBond of
                                SOME e => e
                              | NONE => implicitSmartsBond
                          in
                            appendLig (prev, u);
                            appendLig (u, prev);
                            addBond (prev, u, bExpr, true)
                          end
                    val () =
                      if hasCh andalso hasH1 then
                        appendLig (u, ~1)
                      else ()
                  in
                    loop (nextI, SOME u, NONE)
                  end
              end
        in
          loop (startI, NONE, NONE)
        end

      fun parseTopLevel (i : int) : unit =
        if i >= nLen then ()
        else if String.sub (s, i) = #"(" then
          let
            val grp = !nextGroupId
            val () = nextGroupId := grp + 1
            val afterGrp = parseSegment (i + 1, true, SOME grp)
          in
            if afterGrp >= nLen then ()
            else if String.sub (s, afterGrp) = #"." then
              if afterGrp + 1 >= nLen then
                ChemError.fail (ChemError.Syntax, "SMARTS-TRAILING-DOT",
                  "trailing '.' in SMARTS")
              else parseTopLevel (afterGrp + 1)
            else
              ChemError.fail (ChemError.Syntax, "SMARTS-AFTER-GROUP",
                "expected '.' or end after component group ')' at index " ^ Int.toString afterGrp)
          end
        else
          let
            val afterSeg = parseSegment (i, false, NONE)
          in
            if afterSeg >= nLen then ()
            else if String.sub (s, afterSeg) = #"." then
              if afterSeg + 1 >= nLen then
                ChemError.fail (ChemError.Syntax, "SMARTS-TRAILING-DOT",
                  "trailing '.' in SMARTS")
              else parseTopLevel (afterSeg + 1)
            else
              ChemError.fail (ChemError.Syntax, "SMARTS-TOP",
                "unexpected character at index " ^ Int.toString afterSeg)
          end

      val () = parseTopLevel 0
      val () =
        if not (IntMap.isEmpty (!ringMap)) then
          ChemError.fail (ChemError.Syntax, "SMARTS-UNCLOSED-RING",
            "unclosed ring closure in SMARTS")
        else ()

      val numQAtoms = DynArray.length atomExprs
      val numQBonds = DynArray.length bondList

      val qAtoms = Vector.tabulate (numQAtoms, fn a =>
        let
          val expr = DynArray.sub (atomExprs, a)
          val rawLig = DynArray.sub (ligOrders, a)
          val resLig =
            List.map (fn x =>
              if x <= ~100 then
                case IntMap.find (!slotToNbr, x) of SOME v => v | NONE => x
              else x) rawLig
        in
          {
            id = a,
            expr = expr,
            atomMap = DynArray.sub (atomMaps, a),
            compGroup = DynArray.sub (atomCompGrps, a),
            ligOrder = resLig,
            hasAnyChirality = exprContainsChirality expr,
            hasBracketH1 = DynArray.sub (hasH1Flags, a),
            hasIncoming = DynArray.sub (hasInFlags, a)
          }
        end)

      val qBonds = Vector.tabulate (numQBonds, fn b =>
        let val (su, dv, expr, dSpec) = DynArray.sub (bondList, b)
        in
          {
            id = b,
            src = su,
            dst = dv,
            expr = expr,
            dirSpec = dSpec,
            isDouble = bondExprIsDouble expr
          }
        end)

      val adjArr = Array.array (numQAtoms, [])
      val () =
        let
          fun addRev b =
            if b < 0 then ()
            else
              let val bd = Vector.sub (qBonds, b)
              in
                Array.update (adjArr, #src bd, (#dst bd, b) :: Array.sub (adjArr, #src bd));
                Array.update (adjArr, #dst bd, (#src bd, b) :: Array.sub (adjArr, #dst bd));
                addRev (b - 1)
              end
        in
          addRev (numQBonds - 1)
        end
      val adjVec = Array.vector adjArr

      val edgePairs = List.tabulate (numQBonds, fn b =>
        let val bd = Vector.sub (qBonds, b)
        in (#src bd, #dst bd)
        end)
      val csr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = numQAtoms,
        edges = edgePairs
      }

      (* Extract directional double bonds: double bonds with directional markers on both sides *)
      fun relDirQ (center : int, bd : query_bond) : (int * bool) option =
        case #dirSpec bd of
          NONE => NONE
        | SOME (d, allowU) =>
            let val fromC = (#src bd = center)
            in
              case d of
                ChemMol.DirUp => SOME (if fromC then 1 else ~1, allowU)
              | ChemMol.DirDown => SOME (if fromC then ~1 else 1, allowU)
              | _ => NONE
            end

      val dirDbs =
        let
          fun collect (b, acc) =
            if b >= numQBonds then List.rev acc
            else
              let val bd = Vector.sub (qBonds, b)
              in
                if not (#isDouble bd) then collect (b + 1, acc)
                else
                  let
                    val u = #src bd
                    val v = #dst bd
                    val uNbrs = List.filter (fn (x, _) => x <> v) (Vector.sub (adjVec, u))
                    val vNbrs = List.filter (fn (x, _) => x <> u) (Vector.sub (adjVec, v))
                    fun collectDirs nbrs center =
                      List.mapPartial (fn (x, bx) =>
                        case relDirQ (center, Vector.sub (qBonds, bx)) of
                          NONE => NONE
                        | SOME (dVal, uFlag) => SOME (x, dVal, uFlag)) nbrs
                    fun checkDirsConsistent dirs =
                      case dirs of
                        [] => ()
                      | [_] => ()
                      | [(_, d1, _), (_, d2, _)] =>
                          if d1 = d2 then
                            ChemError.fail (ChemError.Stereo, "SMARTS-DIR-CONFLICT",
                              "contradictory directional bonds on alkene atom in SMARTS")
                          else ()
                      | _ =>
                          ChemError.fail (ChemError.Stereo, "SMARTS-DIR-CONFLICT",
                            "too many directional bonds on alkene atom in SMARTS")
                    val uDirs = collectDirs uNbrs u
                    val vDirs = collectDirs vNbrs v
                    val () = checkDirsConsistent uDirs
                    val () = checkDirsConsistent vDirs
                  in
                    case (uDirs, vDirs) of
                      ((s1, d1, u1) :: _, (s2, d2, u2) :: _) =>
                        collect (b + 1, {
                          qBond = b,
                          u = u,
                          v = v,
                          s1 = s1,
                          s2 = s2,
                          expectCis = (d1 * d2 > 0),
                          allowUnspec = (u1 orelse u2)
                        } :: acc)
                    | _ => collect (b + 1, acc)
                  end
              end
        in
          collect (0, [])
        end

      val hasCompGrps = Vector.exists (fn qa => isSome (#compGroup qa)) qAtoms
      val numCompGrps = !nextGroupId
      val hasSt =
        (not (List.null dirDbs))
        orelse Vector.exists (fn qa => #hasAnyChirality qa) qAtoms
    in
      {
        atoms = qAtoms,
        bonds = qBonds,
        adj = adjVec,
        csr = csr,
        dirDoubleBonds = dirDbs,
        hasCompGroups = hasCompGrps,
        numCompGroups = numCompGrps,
        hasStereo = hasSt
      }
    end

  fun compileWith (lim : ChemLimits.limits) (s : string) : pattern =
    let
      val () = ChemLimits.validate lim
    in
      {
        raw = s,
        limits = lim,
        compiled = compileCore (lim, 0, s)
      }
    end

  fun compile (s : string) : pattern =
    compileWith ChemLimits.defaults s

  fun toString (pat : pattern) : string = #raw pat

  (* ---- Target Molecule Preparation & Predicate Evaluation ---- *)

  fun ensureSanitized (lim : ChemLimits.limits) (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized =>
        ChemPerceive.sanitize {
          aromaticity = #aromaticity ChemPerceive.defaultOptions,
          assignCip = #assignCip ChemPerceive.defaultOptions,
          kekulizeCheck = #kekulizeCheck ChemPerceive.defaultOptions,
          limits = lim
        } mol

  type prep_mol = {
    mol : ChemMol.t,
    n : int,
    m : int,
    csr : GraphCsr.t,
    ringInfo : ChemMol.ring_info,
    sssrRingCount : int vector,
    atomRingSizes : int list vector,
    ringBondCount : int vector,
    compId : int vector,
    numComps : int
  }

  fun prepareTarget (lim : ChemLimits.limits) (mol0 : ChemMol.t) : prep_mol =
    let
      val () = ChemLimits.validate lim
      val mol = ensureSanitized lim mol0
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val () =
        if n > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "SMARTS-MAX-ATOMS",
            "target atom count " ^ Int.toString n ^ " exceeds maxAtoms " ^ Int.toString (#maxAtoms lim))
        else if m > #maxBonds lim then
          ChemError.fail (ChemError.LimitExceeded, "SMARTS-MAX-BONDS",
            "target bond count " ^ Int.toString m ^ " exceeds maxBonds " ^ Int.toString (#maxBonds lim))
        else ()
      val ri =
        case ChemMol.ringInfo mol of
          SOME r => r
        | NONE => ChemPerceive.perceiveRings lim mol
      val sssrArr = Array.array (n, 0)
      val () = List.app (fn {atoms, ...} =>
        List.app (fn a => Array.update (sssrArr, a, Array.sub (sssrArr, a) + 1)) atoms)
        (#sssr ri)

      val sizesArr = Array.array (n, [] : int list)
      val () = List.app (fn {atoms, ...} =>
        let val sz = List.length atoms
        in
          List.app (fn a => Array.update (sizesArr, a, sz :: Array.sub (sizesArr, a))) atoms
        end) (#relevantCycles ri)

      val rbArr = Array.array (n, 0)
      val bMem = #bondRingMembership ri
      val () =
        let
          fun loopB b =
            if b >= m then ()
            else
              (if Vector.sub (bMem, b) then
                 let val bd = ChemMol.bond (mol, b)
                 in
                   Array.update (rbArr, #src bd, Array.sub (rbArr, #src bd) + 1);
                   Array.update (rbArr, #dst bd, Array.sub (rbArr, #dst bd) + 1)
                 end
               else ();
               loopB (b + 1))
        in
          loopB 0
        end

      val compArr = Array.array (n, ~1)
      val compCntRef = ref 0
      val () =
        let
          fun bfs start =
            let
              val c = !compCntRef
              val () = compCntRef := c + 1
              val q = DynArray.new (16, 0)
              val () = Array.update (compArr, start, c)
              val () = DynArray.push (q, start)
              fun step h =
                if h >= DynArray.length q then ()
                else
                  let val u = DynArray.sub (q, h)
                  in
                    List.app (fn (v, _) =>
                      if Array.sub (compArr, v) < 0 then
                        (Array.update (compArr, v, c); DynArray.push (q, v))
                      else ()) (ChemMol.neighbors (mol, u));
                    step (h + 1)
                  end
            in
              step 0
            end
          fun scan a =
            if a >= n then ()
            else
              (if Array.sub (compArr, a) < 0 then bfs a else ();
               scan (a + 1))
        in
          scan 0
        end
    in
      {
        mol = mol,
        n = n,
        m = m,
        csr = ChemMol.toGraphCsr mol,
        ringInfo = ri,
        sssrRingCount = Array.vector sssrArr,
        atomRingSizes = Array.vector sizesArr,
        ringBondCount = Array.vector rbArr,
        compId = Array.vector compArr,
        numComps = !compCntRef
      }
    end

  fun relDirMol (center : int, bd : ChemMol.bond) : int =
    let
      val d = #dir bd
      val fromC = (#src bd = center)
    in
      case d of
        ChemMol.DirUp => if fromC then 1 else ~1
      | ChemMol.DirDown => if fromC then ~1 else 1
      | _ => 0
    end

  (* Check whether target double bond b = (tu, tv) has ts1 and ts2 cis (SOME true),
     trans (SOME false), or unspecified (NONE). *)
  fun doubleBondIsCis (mol : ChemMol.t, b : int, tu : int, tv : int, ts1 : int, ts2 : int) : bool option =
    let
      val bd = ChemMol.bond (mol, b)
      val uNbrs = List.filter (fn (x, _) => x <> tv) (ChemMol.neighbors (mol, tu))
      val vNbrs = List.filter (fn (x, _) => x <> tu) (ChemMol.neighbors (mol, tv))
      fun findMolDir nbrs center =
        List.foldl (fn ((x, bx), acc) =>
          case acc of
            SOME _ => acc
          | NONE =>
              let val d = relDirMol (center, ChemMol.bond (mol, bx))
              in if d <> 0 then SOME (x, d) else NONE
              end) NONE nbrs
    in
      case (findMolDir uNbrs tu, findMolDir vNbrs tv) of
        (SOME (xu, du), SOME (xv, dv)) =>
          let
            val xuXvCis = (du * dv > 0)
            val sameU = (ts1 = xu)
            val sameV = (ts2 = xv)
          in
            SOME (xuXvCis <> (sameU <> sameV))
          end
      | _ =>
          let
            val st = #stereo bd
          in
            if st = ChemMol.BondStereoNone orelse st = ChemMol.StereoEither then
              NONE
            else
              (* Check non-degenerate 3D coords first if available, else stereoAtoms *)
              let
                fun fromStereoAtoms () =
                  case (st, #stereoAtoms bd) of
                    (ChemMol.StereoCis, SOME (sa, sb)) =>
                      let
                        val (sa', sb') =
                          if (sa >= 0 andalso isSome (ChemMol.bondBetween (mol, tu, sa)))
                             orelse (sb >= 0 andalso isSome (ChemMol.bondBetween (mol, tv, sb)))
                          then (sa, sb)
                          else (sb, sa)
                        val sameU = (ts1 = sa')
                        val sameV = (ts2 = sb')
                      in
                        SOME (not (sameU <> sameV))
                      end
                  | (ChemMol.StereoTrans, SOME (sa, sb)) =>
                      let
                        val (sa', sb') =
                          if (sa >= 0 andalso isSome (ChemMol.bondBetween (mol, tu, sa)))
                             orelse (sb >= 0 andalso isSome (ChemMol.bondBetween (mol, tv, sb)))
                          then (sa, sb)
                          else (sb, sa)
                        val sameU = (ts1 = sa')
                        val sameV = (ts2 = sb')
                      in
                        SOME (sameU <> sameV)
                      end
                  | (ChemMol.StereoZ, SOME (sa, sb)) =>
                      let
                        val (sa', sb') =
                          if (sa >= 0 andalso isSome (ChemMol.bondBetween (mol, tu, sa)))
                             orelse (sb >= 0 andalso isSome (ChemMol.bondBetween (mol, tv, sb)))
                          then (sa, sb)
                          else (sb, sa)
                        val sameU = (ts1 = sa')
                        val sameV = (ts2 = sb')
                      in
                        SOME (not (sameU <> sameV))
                      end
                  | (ChemMol.StereoE, SOME (sa, sb)) =>
                      let
                        val (sa', sb') =
                          if (sa >= 0 andalso isSome (ChemMol.bondBetween (mol, tu, sa)))
                             orelse (sb >= 0 andalso isSome (ChemMol.bondBetween (mol, tv, sb)))
                          then (sa, sb)
                          else (sb, sa)
                        val sameU = (ts1 = sa')
                        val sameV = (ts2 = sb')
                      in
                        SOME (sameU <> sameV)
                      end
                  | _ => NONE
              in
                case List.find (fn c => #is3d c) (ChemMol.conformers mol) of
                  SOME conf =>
                    let
                      val cs = #coords conf
                      val p1 = Vector.sub (cs, ts1)
                      val pu = Vector.sub (cs, tu)
                      val pv = Vector.sub (cs, tv)
                      val p2 = Vector.sub (cs, ts2)
                      val v1 = Geom3d.diff3 (pu, p1)
                      val v2 = Geom3d.diff3 (pv, pu)
                      val v3 = Geom3d.diff3 (p2, pv)
                      val n1 = Geom3d.cross3 (v1, v2)
                      val n2 = Geom3d.cross3 (v2, v3)
                    in
                      if Geom3d.norm3 n1 > 1.0e~6 andalso Geom3d.norm3 n2 > 1.0e~6 then
                        let val dih = Real.abs (Geom3d.dihedral3 (p1, pu, pv, p2))
                        in if dih < Math.pi * 0.5 then SOME true else SOME false
                        end
                      else fromStereoAtoms ()
                    end
                | NONE => fromStereoAtoms ()
              end
          end
    end

  fun checkCompGroups (pat : compiled_pattern, prep : prep_mol, mapping : int vector) : bool =
    if not (#hasCompGroups pat) then true
    else
      let
        val qAtoms = #atoms pat
        val k = Vector.length qAtoms
        val grpToComp : int IntMap.map ref = ref IntMap.empty
        val compToGrp : int IntMap.map ref = ref IntMap.empty
        fun loop q =
          if q >= k then true
          else
            case #compGroup (Vector.sub (qAtoms, q)) of
              NONE => loop (q + 1)
            | SOME g =>
                let
                  val t = Vector.sub (mapping, q)
                  val cid = Vector.sub (#compId prep, t)
                in
                  case (IntMap.find (!grpToComp, g), IntMap.find (!compToGrp, cid)) of
                    (SOME prevCid, _) =>
                      if prevCid = cid then loop (q + 1) else false
                  | (NONE, SOME prevG) =>
                      if prevG = g then loop (q + 1) else false
                  | (NONE, NONE) =>
                      (grpToComp := IntMap.insert (!grpToComp, g, cid);
                       compToGrp := IntMap.insert (!compToGrp, cid, g);
                       loop (q + 1))
                end
      in
        loop 0
      end

  fun evalAtomExprCore (prep : prep_mol,
                        evalRec : compiled_pattern * int -> bool,
                        evalChiral : bool * (ChemMol.atom_stereo * bool) -> bool,
                        expr : atom_expr,
                        t : int) : bool =
    let
      val mol = #mol prep
      val ri = #ringInfo prep
      val at = ChemMol.atom (mol, t)
      fun ev (pol : bool, e : atom_expr) : bool =
        case e of
          AtomTrue => true
        | AtomWildcard => true
        | AtomAromatic => #aromatic at
        | AtomAliphatic => #atomicNum at > 0 andalso not (#aromatic at)
        | AtomElem (z, NONE) => #atomicNum at = z
        | AtomElem (z, SOME reqArom) => #atomicNum at = z andalso #aromatic at = reqArom
        | AtomDegree d => ChemMol.degree (mol, t) = d
        | AtomTotalConn x => ChemMol.degree (mol, t) + #explicitH at + #implicitH at = x
        | AtomTotalH h => ChemMol.totalHydrogens (mol, t) = h
        | AtomImplicitH NONE => (#explicitH at + #implicitH at) >= 1
        | AtomImplicitH (SOME h) => (#explicitH at + #implicitH at) = h
        | AtomValence v => ChemMol.totalValence (mol, t) = v
        | AtomRingCount NONE => Vector.sub (#atomRingMembership ri, t)
        | AtomRingCount (SOME rc) =>
            if rc = 0 then List.null (Vector.sub (#atomRingSizes prep, t))
            else Vector.sub (#sssrRingCount prep, t) = rc
        | AtomRingSize NONE => Vector.sub (#atomRingMembership ri, t)
        | AtomRingSize (SOME rsz) =>
            if rsz = 0 then List.null (Vector.sub (#atomRingSizes prep, t))
            else List.exists (fn sz => sz = rsz) (Vector.sub (#atomRingSizes prep, t))
        | AtomRingBonds NONE => Vector.sub (#ringBondCount prep, t) >= 1
        | AtomRingBonds (SOME rb) => Vector.sub (#ringBondCount prep, t) = rb
        | AtomCharge q => #formalCharge at = q
        | AtomIsotope m =>
            if m = 0 then not (isSome (#isotope at))
            else #isotope at = SOME m
        | AtomChirality ch => evalChiral (pol, ch)
        | AtomRecursive subPat => evalRec (subPat, t)
        | AtomNot e1 => not (ev (not pol, e1))
        | AtomAnd (e1, e2) => ev (pol, e1) andalso ev (pol, e2)
        | AtomOr (e1, e2) => ev (pol, e1) orelse ev (pol, e2)
    in
      ev (true, expr)
    end

  fun checkMappingStereo (pat : compiled_pattern, prep : prep_mol,
                          evalRec : compiled_pattern * int -> bool,
                          mapping : int vector) : bool =
    if not (#hasStereo pat) then true
    else
      let
        val mol = #mol prep
        val qAtoms = #atoms pat
        val k = Vector.length qAtoms

        fun checkAtom q =
          if q >= k then true
          else
            let val qa = Vector.sub (qAtoms, q)
            in
              if not (#hasAnyChirality qa) then checkAtom (q + 1)
              else
                let
                  val t = Vector.sub (mapping, q)
                  val tat = ChemMol.atom (mol, t)
                  val tSt = #stereo tat
                  val tNbrs = List.map #1 (ChemMol.neighbors (mol, t))
                  val tLigs =
                    if List.length tNbrs = 3 then tNbrs @ [~1]
                    else tNbrs
                  val qLigs = #ligOrder qa

                  fun evalChiralExact (_ : bool, (qSt : ChemMol.atom_stereo, allowUnspec : bool)) : bool =
                    if tSt = ChemMol.AtomStereoNone then allowUnspec
                    else if tSt <> ChemMol.TetraCW andalso tSt <> ChemMol.TetraCCW then false
                    else
                      let
                        val mappedBase =
                          List.map (fn ql =>
                            if ql >= 0 then Vector.sub (mapping, ql)
                            else
                              (* Query H ligand: match explicit H neighbor on target if 4 explicit nbrs, else ~1 *)
                              if List.length tNbrs = 4 then
                                let
                                  val mappedNbrs =
                                    List.mapPartial (fn ql2 =>
                                      if ql2 >= 0 then SOME (Vector.sub (mapping, ql2)) else NONE) qLigs
                                  val hCand =
                                    List.find (fn tn =>
                                      #atomicNum (ChemMol.atom (mol, tn)) = 1
                                      andalso not (List.exists (fn mn => mn = tn) mappedNbrs)) tNbrs
                                in
                                  case hCand of SOME hn => hn | NONE => ~1
                                end
                              else ~1) qLigs
                        val mappedQLigs =
                          if List.length mappedBase = 3 andalso List.length tLigs = 4 then
                            (* 3-neighbor query without H1: insert unique unmatched 4th ligand
                               at OpenSMILES H-slot (pos 0 if root atom, pos 1 after incoming parent). *)
                            let
                              val rem =
                                List.filter (fn tLig =>
                                  not (List.exists (fn ml => ml = tLig) mappedBase)) tLigs
                            in
                              case (rem, mappedBase) of
                                ([unmatched4], l0 :: restL) =>
                                  if #hasIncoming qa then l0 :: unmatched4 :: restL
                                  else unmatched4 :: l0 :: restL
                              | _ => mappedBase
                            end
                          else mappedBase
                      in
                        if List.length mappedQLigs = 4 andalso List.length tLigs = 4 then
                          let val odd = parityIsOdd (mappedQLigs, tLigs)
                          in (qSt = tSt) <> odd
                          end
                        else true
                      end
                in
                  if evalAtomExprCore (prep, evalRec, evalChiralExact, #expr qa, t) then
                    checkAtom (q + 1)
                  else false
                end
            end

        fun checkDbs [] = true
          | checkDbs ({qBond = _, u, v, s1, s2, expectCis, allowUnspec} :: rest) =
              let
                val tu = Vector.sub (mapping, u)
                val tv = Vector.sub (mapping, v)
                val ts1 = Vector.sub (mapping, s1)
                val ts2 = Vector.sub (mapping, s2)
              in
                case ChemMol.bondBetween (mol, tu, tv) of
                  NONE => false
                | SOME tb =>
                    (case doubleBondIsCis (mol, tb, tu, tv, ts1, ts2) of
                       NONE => if allowUnspec then checkDbs rest else false
                     | SOME isCis =>
                         if isCis = expectCis then checkDbs rest else false)
              end
      in
        checkAtom 0 andalso checkDbs (#dirDoubleBonds pat)
      end

  fun evalBondExpr (prep : prep_mol, expr : bond_expr, b : int) : bool =
    let
      val bd = ChemMol.bond (#mol prep, b)
      fun ev e =
        case e of
          BondTrue => true
        | BondOrder ChemMol.BondAny => true
        | BondOrder ChemMol.Single => #order bd = ChemMol.Single andalso not (#aromatic bd)
        | BondOrder ChemMol.Double => #order bd = ChemMol.Double andalso not (#aromatic bd)
        | BondOrder ChemMol.Triple => #order bd = ChemMol.Triple
        | BondOrder ChemMol.Quadruple => #order bd = ChemMol.Quadruple
        | BondOrder ChemMol.Aromatic => #order bd = ChemMol.Aromatic orelse #aromatic bd
        | BondOrder ord => #order bd = ord
        | BondInRing => Vector.sub (#bondRingMembership (#ringInfo prep), b)
        | BondDir _ => #order bd = ChemMol.Single andalso not (#aromatic bd)
        | BondNot e1 => not (ev e1)
        | BondAnd (e1, e2) => ev e1 andalso ev e2
        | BondOr (e1, e2) => ev e1 orelse ev e2
    in
      ev expr
    end

  fun runPattern (lim : ChemLimits.limits,
                  pat : compiled_pattern,
                  prep : prep_mol,
                  anchorZeroOpt : int option,
                  wantFirstOnly : bool,
                  statesRemaining : int ref) : int vector list =
    let
      val k = Vector.length (#atoms pat)
      val n = #n prep
    in
      if k = 0 orelse k > n then []
      else if #numCompGroups pat > #numComps prep then []
      else
        let
          val mol = #mol prep
          val qAtoms = #atoms pat
          val qBonds = #bonds pat

          val () =
            if !statesRemaining <= 0 then
              ChemError.fail (ChemError.LimitExceeded, "SMARTS-MATCH-STATES",
                "SMARTS search exceeded maxMatchStates " ^ Int.toString (#maxMatchStates lim))
            else ()

          fun evalRec (subPat : compiled_pattern, t : int) : bool =
            let
              val () = statesRemaining := !statesRemaining - 1
              val () =
                if !statesRemaining < 0 then
                  ChemError.fail (ChemError.LimitExceeded, "SMARTS-MATCH-STATES",
                    "SMARTS recursive search exceeded maxMatchStates "
                    ^ Int.toString (#maxMatchStates lim))
                else ()
              val res = runPattern (lim, subPat, prep, SOME t, true, statesRemaining)
            in
              not (List.null res)
            end

          fun evalAtomExprVF2 (expr : atom_expr, t : int) : bool =
            let
              val tat = ChemMol.atom (mol, t)
              fun evalChiralVF2 (pol : bool, (_ : ChemMol.atom_stereo, allowUnspec : bool)) : bool =
                if pol then allowUnspec orelse #stereo tat <> ChemMol.AtomStereoNone
                else false
            in
              evalAtomExprCore (prep, evalRec, evalChiralVF2, expr, t)
            end

          val adjZeroSet =
            case anchorZeroOpt of
              NONE => IntSet.empty
            | SOME _ =>
                List.foldl (fn ((nbr, _), acc) => IntSet.add (acc, nbr))
                  IntSet.empty (Vector.sub (#adj pat, 0))

          (* Precompute/memoize per-(q, t) atom compatibility without 31-bit overflow or OOM. *)
          val cacheCap = IntInf.fromInt (Int.min (262144, Int.max (4096, #maxMatchStates lim)))
          val knInf = IntInf.* (IntInf.fromInt k, IntInf.fromInt n)
          val useDenseCache = IntInf.<= (knInf, cacheCap)
          val denseCache =
            if useDenseCache then SOME (Array.array (k * n, NONE : bool option))
            else NONE
          val sparseCache =
            if useDenseCache then NONE
            else SOME (Array.array (k, IntMap.empty : bool IntMap.map))

          val localStates = ref 0
          fun chargeLocal () =
            (localStates := !localStates + 1;
             if !localStates > !statesRemaining then
               ChemError.fail (ChemError.LimitExceeded, "SMARTS-MATCH-STATES",
                 "SMARTS search exceeded maxMatchStates " ^ Int.toString (#maxMatchStates lim))
             else ())

          fun nodeMatch (q : int, t : int) : bool =
            let
              val anchorOk =
                case anchorZeroOpt of
                  NONE => true
                | SOME t0 =>
                    if q = 0 then t = t0
                    else if IntSet.member (adjZeroSet, q) then
                      isSome (ChemMol.bondBetween (mol, t0, t))
                    else true
            in
              if not anchorOk then false
              else
                case denseCache of
                  SOME arr =>
                    let val idx = q * n + t
                    in
                      case Array.sub (arr, idx) of
                        SOME b => (chargeLocal (); b)
                      | NONE =>
                          let val b = evalAtomExprVF2 (#expr (Vector.sub (qAtoms, q)), t)
                          in
                            Array.update (arr, idx, SOME b);
                            b
                          end
                    end
                | NONE =>
                    let
                      val sArr = Option.valOf sparseCache
                      val mp = Array.sub (sArr, q)
                    in
                      case IntMap.find (mp, t) of
                        SOME b => (chargeLocal (); b)
                      | NONE =>
                          let val b = evalAtomExprVF2 (#expr (Vector.sub (qAtoms, q)), t)
                          in
                            Array.update (sArr, q, IntMap.insert (mp, t, b));
                            b
                          end
                    end
            end

          fun edgeMatch (qb : int, tb : int) : bool =
            (chargeLocal ();
             evalBondExpr (prep, #expr (Vector.sub (qBonds, qb)), tb))

          val needPostFilter = #hasStereo pat orelse #hasCompGroups pat

          val budgetNow = Int.max (1, !statesRemaining)
          val gLim : GraphLimits.limits = {
            maxNodes = Int.max (#maxAtoms lim, Int.max (n, k)),
            maxEdges = Int.max (#maxBonds lim, Int.max (#m prep, Vector.length qBonds)),
            maxCrossings = 0,
            maxIsoStates = budgetNow,
            exactBudget = #exactBudget GraphLimits.defaultLimits
          }
          val vf2Opts : GraphIso.vf2_options = {
            limits = gLim,
            predicates = {nodeMatch = SOME nodeMatch, edgeMatch = SOME edgeMatch},
            maxMatches = if wantFirstOnly andalso not needPostFilter then SOME 1 else NONE
          }
          val rawMaps =
            GraphIso.vf2SubgraphIso GraphIso.Monomorphic vf2Opts
              (GraphCsr.fullView (#csr pat), GraphCsr.fullView (#csr prep))
            handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
              ChemError.fail (ChemError.LimitExceeded, "SMARTS-MATCH-STATES", message)

          val () = statesRemaining := Int.max (0, !statesRemaining - Int.max (1, !localStates))

          val validMaps =
            if not needPostFilter then rawMaps
            else
              List.filter (fn mp =>
                checkCompGroups (pat, prep, mp)
                andalso checkMappingStereo (pat, prep, evalRec, mp)) rawMaps
        in
          if wantFirstOnly then
            case validMaps of [] => [] | m0 :: _ => [m0]
          else validMaps
        end
    end

  fun matches (pat : pattern, mol : ChemMol.t) : ChemMol.atom_id list list =
    let
      val lim = #limits pat
      val cpat = #compiled pat
      val prep = prepareTarget lim mol
      val statesRef = ref (Int.max (1, #maxMatchStates lim))
      val rawMaps = runPattern (lim, cpat, prep, NONE, false, statesRef)
      val tuples = List.map (fn v => Vector.foldr op:: [] v) rawMaps

      (* Deduplicate by sorted atom-ID set keeping lexicographically smallest tuple *)
      val keyPairs =
        List.map (fn tup => (ListSort.sort Int.compare tup, tup)) tuples
      val sortedPairs =
        ListSort.sort (fn ((k1, t1), (k2, t2)) =>
          case cmpIntList (k1, k2) of
            EQUAL => cmpIntList (t1, t2)
          | ord => ord) keyPairs

      fun dedup ([], _, acc) = acc
        | dedup ((k, t) :: rest, prevKeyOpt, acc) =
            case prevKeyOpt of
              SOME pk =>
                if cmpIntList (k, pk) = EQUAL then dedup (rest, prevKeyOpt, acc)
                else dedup (rest, SOME k, t :: acc)
            | NONE => dedup (rest, SOME k, t :: acc)
      val uniqueTuples = dedup (sortedPairs, NONE, [])
    in
      ListSort.sort cmpIntList uniqueTuples
    end

  fun hasMatch (pat : pattern, mol : ChemMol.t) : bool =
    let
      val lim = #limits pat
      val cpat = #compiled pat
      val prep = prepareTarget lim mol
      val statesRef = ref (Int.max (1, #maxMatchStates lim))
      val res = runPattern (lim, cpat, prep, NONE, true, statesRef)
    in
      not (List.null res)
    end

  (* ---- Molecular Graph Isomorphism ---- *)

  fun molHasStereo (mol : ChemMol.t) : bool =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      fun checkA a =
        if a >= n then false
        else if #stereo (ChemMol.atom (mol, a)) <> ChemMol.AtomStereoNone then true
        else checkA (a + 1)
      fun checkB b =
        if b >= m then false
        else
          let val st = #stereo (ChemMol.bond (mol, b))
          in
            if st <> ChemMol.BondStereoNone andalso st <> ChemMol.StereoEither then true
            else checkB (b + 1)
          end
    in
      checkA 0 orelse checkB 0
    end

  fun checkIsoStereo (m1 : ChemMol.t, m2 : ChemMol.t) (mp : int vector) : bool =
    let
      val n = ChemMol.atomCount m1
      val m = ChemMol.bondCount m1

      fun checkAtoms a =
        if a >= n then true
        else
          let
            val at1 = ChemMol.atom (m1, a)
            val a2 = Vector.sub (mp, a)
            val at2 = ChemMol.atom (m2, a2)
            val st1 = #stereo at1
            val st2 = #stereo at2
          in
            if st1 = ChemMol.AtomStereoNone andalso st2 = ChemMol.AtomStereoNone then
              checkAtoms (a + 1)
            else if (st1 = ChemMol.TetraCW orelse st1 = ChemMol.TetraCCW)
                    andalso (st2 = ChemMol.TetraCW orelse st2 = ChemMol.TetraCCW) then
              let
                val nbrs1 = List.map #1 (ChemMol.neighbors (m1, a))
                val nbrs2 = List.map #1 (ChemMol.neighbors (m2, a2))
                val ligs1 = if List.length nbrs1 = 3 then nbrs1 @ [~1] else nbrs1
                val ligs2 = if List.length nbrs2 = 3 then nbrs2 @ [~1] else nbrs2
                val mapped1 = List.map (fn x => if x < 0 then ~1 else Vector.sub (mp, x)) ligs1
              in
                if List.length mapped1 = 4 andalso List.length ligs2 = 4 then
                  let
                    val odd = parityIsOdd (mapped1, ligs2)
                    val ok = (st1 = st2) <> odd
                  in
                    if ok then checkAtoms (a + 1) else false
                  end
                else if st1 = st2 then checkAtoms (a + 1)
                else false
              end
            else if st1 = st2 then checkAtoms (a + 1)
            else false
          end

      fun checkBonds b =
        if b >= m then true
        else
          let
            val bd1 = ChemMol.bond (m1, b)
            val u1 = #src bd1
            val v1 = #dst bd1
            val u2 = Vector.sub (mp, u1)
            val v2 = Vector.sub (mp, v1)
          in
            case ChemMol.bondBetween (m2, u2, v2) of
              NONE => false
            | SOME b2 =>
                if #order bd1 <> ChemMol.Double then checkBonds (b + 1)
                else
                  let
                    val st1 = #stereo bd1
                    val st2 = #stereo (ChemMol.bond (m2, b2))
                    val spec1 = st1 <> ChemMol.BondStereoNone andalso st1 <> ChemMol.StereoEither
                    val spec2 = st2 <> ChemMol.BondStereoNone andalso st2 <> ChemMol.StereoEither
                  in
                    if not spec1 andalso not spec2 then checkBonds (b + 1)
                    else if spec1 <> spec2 then false
                    else
                      let
                        val u1Nbrs = List.filter (fn (x, _) => x <> v1) (ChemMol.neighbors (m1, u1))
                        val v1Nbrs = List.filter (fn (x, _) => x <> u1) (ChemMol.neighbors (m1, v1))
                      in
                        case (u1Nbrs, v1Nbrs) of
                          ((s1, _) :: _, (s2, _) :: _) =>
                            let
                              val ts1 = Vector.sub (mp, s1)
                              val ts2 = Vector.sub (mp, s2)
                            in
                              case (doubleBondIsCis (m1, b, u1, v1, s1, s2),
                                    doubleBondIsCis (m2, b2, u2, v2, ts1, ts2)) of
                                (SOME c1, SOME c2) =>
                                  if c1 = c2 then checkBonds (b + 1) else false
                              | _ =>
                                  if #cip bd1 = #cip (ChemMol.bond (m2, b2)) then checkBonds (b + 1)
                                  else false
                            end
                        | _ => checkBonds (b + 1)
                      end
                  end
          end
    in
      checkAtoms 0 andalso checkBonds 0
    end

  fun isIsomorphic {includeStereo : bool} (m1Raw : ChemMol.t, m2Raw : ChemMol.t) : bool =
    let
      val lim = ChemLimits.defaults
      val m1 = ensureSanitized lim m1Raw
      val m2 = ensureSanitized lim m2Raw
      val n1 = ChemMol.atomCount m1
      val n2 = ChemMol.atomCount m2
      val b1 = ChemMol.bondCount m1
      val b2 = ChemMol.bondCount m2
    in
      if n1 <> n2 orelse b1 <> b2 then false
      else if n1 = 0 then true
      else
        let
          val checkSt = includeStereo andalso (molHasStereo m1 orelse molHasStereo m2)
          fun cipCompatible (NONE, _) = true
            | cipCompatible (_, NONE) = true
            | cipCompatible (SOME (c1 : ChemMol.cip_label), SOME c2) = (c1 = c2)
          fun nodeMatch (a1, a2) =
            let
              val at1 = ChemMol.atom (m1, a1)
              val at2 = ChemMol.atom (m2, a2)
            in
              #atomicNum at1 = #atomicNum at2
              andalso #formalCharge at1 = #formalCharge at2
              andalso #isotope at1 = #isotope at2
              andalso #aromatic at1 = #aromatic at2
              andalso #radicals at1 = #radicals at2
              andalso ChemMol.totalHydrogens (m1, a1) = ChemMol.totalHydrogens (m2, a2)
              andalso (not checkSt orelse cipCompatible (#cip at1, #cip at2))
            end
          fun edgeMatch (e1, e2) =
            let
              val bd1 = ChemMol.bond (m1, e1)
              val bd2 = ChemMol.bond (m2, e2)
            in
              #order bd1 = #order bd2
              andalso #aromatic bd1 = #aromatic bd2
              andalso (not checkSt orelse cipCompatible (#cip bd1, #cip bd2))
            end
          val gLim : GraphLimits.limits = {
            maxNodes = Int.max (#maxAtoms lim, n1),
            maxEdges = Int.max (#maxBonds lim, b1),
            maxCrossings = 0,
            maxIsoStates = #maxMatchStates lim,
            exactBudget = #exactBudget GraphLimits.defaultLimits
          }
          val opts : GraphIso.vf2_options = {
            limits = gLim,
            predicates = {nodeMatch = SOME nodeMatch, edgeMatch = SOME edgeMatch},
            maxMatches = if checkSt then NONE else SOME 1
          }
          val vw1 = GraphCsr.fullView (ChemMol.toGraphCsr m1)
          val vw2 = GraphCsr.fullView (ChemMol.toGraphCsr m2)
        in
          if not checkSt then
            Option.isSome (GraphIso.vf2Iso opts (vw1, vw2))
            handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
              ChemError.fail (ChemError.LimitExceeded, "SMARTS-ISO-STATES", message)
          else
            let
              val maps =
                GraphIso.vf2AllIso opts (vw1, vw2)
                handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
                  ChemError.fail (ChemError.LimitExceeded, "SMARTS-ISO-STATES", message)
            in
              List.exists (checkIsoStereo (m1, m2)) maps
            end
        end
    end

  (* ---- Maximum Common Connected Substructure (findMcs) ---- *)

  exception McsCanceled

  fun mcsAtomCompat (opts : mcs_options,
                     p1 : prep_mol, u1 : int,
                     p2 : prep_mol, u2 : int) : bool =
    let
      val at1 = ChemMol.atom (#mol p1, u1)
      val at2 = ChemMol.atom (#mol p2, u2)
      val baseOk =
        case #atomCompare opts of
          McsAtomAny => true
        | McsAtomElements => #atomicNum at1 = #atomicNum at2
        | McsAtomExact =>
            #atomicNum at1 = #atomicNum at2
            andalso #formalCharge at1 = #formalCharge at2
            andalso #isotope at1 = #isotope at2
            andalso #aromatic at1 = #aromatic at2
    in
      baseOk andalso
      (not (#ringMatchesRingOnly opts)
       orelse Vector.sub (#atomRingMembership (#ringInfo p1), u1)
              = Vector.sub (#atomRingMembership (#ringInfo p2), u2))
    end

  fun mcsBondCompat (opts : mcs_options,
                     p1 : prep_mol, b1 : int,
                     p2 : prep_mol, b2 : int) : bool =
    let
      val bd1 = ChemMol.bond (#mol p1, b1)
      val bd2 = ChemMol.bond (#mol p2, b2)
      val o1 = #order bd1
      val o2 = #order bd2
      val baseOk =
        case #bondCompare opts of
          McsBondAny => true
        | McsBondOrderExact =>
            o1 = o2 andalso #aromatic bd1 = #aromatic bd2
        | McsBondOrderRelaxed =>
            (o1 = o2 andalso #aromatic bd1 = #aromatic bd2)
            orelse ((o1 = ChemMol.Aromatic orelse #aromatic bd1)
                    andalso (o2 = ChemMol.Single orelse o2 = ChemMol.Double
                             orelse o2 = ChemMol.Aromatic orelse #aromatic bd2))
            orelse ((o2 = ChemMol.Aromatic orelse #aromatic bd2)
                    andalso (o1 = ChemMol.Single orelse o1 = ChemMol.Double
                             orelse o1 = ChemMol.Aromatic orelse #aromatic bd1))
    in
      baseOk andalso
      (not (#ringMatchesRingOnly opts orelse #completeRingsOnly opts)
       orelse Vector.sub (#bondRingMembership (#ringInfo p1), b1)
              = Vector.sub (#bondRingMembership (#ringInfo p2), b2))
    end

  (* Check that every ring bond in activeEdges lies on a simple cycle inside activeEdges *)
  fun isRingComplete (p0 : prep_mol, activeAtoms : bool array, activeEdges : bool array) : bool =
    let
      val m0 = #m p0
      val n0 = #n p0
      val mol0 = #mol p0
      val bMem = #bondRingMembership (#ringInfo p0)
      fun canReachWithout (src : int, dst : int, skipB : int) : bool =
        let
          val vis = Array.array (n0, false)
          val q = DynArray.new (16, 0)
          val () = Array.update (vis, src, true)
          val () = DynArray.push (q, src)
          fun bfs h =
            if h >= DynArray.length q then false
            else
              let val u = DynArray.sub (q, h)
              in
                if u = dst then true
                else
                  (List.app (fn (v, b) =>
                    if b <> skipB andalso Array.sub (activeEdges, b)
                       andalso Array.sub (activeAtoms, v) andalso not (Array.sub (vis, v))
                    then (Array.update (vis, v, true); DynArray.push (q, v))
                    else ()) (ChemMol.neighbors (mol0, u));
                   bfs (h + 1))
              end
        in
          bfs 0
        end
      fun checkB b =
        if b >= m0 then true
        else if Array.sub (activeEdges, b) andalso Vector.sub (bMem, b) then
          let val bd = ChemMol.bond (mol0, b)
          in
            if canReachWithout (#src bd, #dst bd, b) then checkB (b + 1)
            else false
          end
        else checkB (b + 1)
    in
      checkB 0
    end

  fun emitMcsSmarts (opts : mcs_options, p0 : prep_mol,
                     subAtoms : bool vector, subEdges : bool vector) : string =
    let
      val n0 = #n p0
      val m0 = #m p0
      val mol0 = #mol p0
      val ri0 = #ringInfo p0

      fun atomToken (u : int) : string =
        let
          val at = ChemMol.atom (mol0, u)
          val ringSuffix =
            if #ringMatchesRingOnly opts then
              if Vector.sub (#atomRingMembership ri0, u) then ";R" else ";!R"
            else ""
        in
          case #atomCompare opts of
            McsAtomAny =>
              if ringSuffix = "" then "*" else "[*" ^ ringSuffix ^ "]"
          | McsAtomElements =>
              let val base = if #atomicNum at = 0 then "*" else "#" ^ Int.toString (#atomicNum at)
              in "[" ^ base ^ ringSuffix ^ "]"
              end
          | McsAtomExact =>
              let
                val base = if #atomicNum at = 0 then "*" else "#" ^ Int.toString (#atomicNum at)
                val aromS = if #aromatic at then ";a" else ";A"
                val q = #formalCharge at
                val chS =
                  if q > 0 then ";+" ^ Int.toString q
                  else if q < 0 then ";-" ^ Int.toString (~q)
                  else ""
                val isoS =
                  case #isotope at of
                    NONE => ""
                  | SOME m => ";" ^ Int.toString m
              in
                "[" ^ base ^ aromS ^ chS ^ isoS ^ ringSuffix ^ "]"
              end
        end

      fun bondToken (b : int) : string =
        let
          val bd = ChemMol.bond (mol0, b)
          val ringSuffix =
            if #ringMatchesRingOnly opts orelse #completeRingsOnly opts then
              if Vector.sub (#bondRingMembership ri0, b) then ";@" else ";!@"
            else ""
          val base =
            case #bondCompare opts of
              McsBondAny => "~"
            | McsBondOrderExact =>
                (case #order bd of
                   ChemMol.Single => if #aromatic bd then ":" else "-"
                 | ChemMol.Double => if #aromatic bd then ":" else "="
                 | ChemMol.Triple => "#"
                 | ChemMol.Quadruple => "$"
                 | ChemMol.Aromatic => ":"
                 | _ => "~")
            | McsBondOrderRelaxed =>
                (case #order bd of
                   ChemMol.Single => if #aromatic bd then "-,=,:" else "-,:"
                 | ChemMol.Double => if #aromatic bd then "-,=,:" else "=,:"
                 | ChemMol.Triple => "#"
                 | ChemMol.Quadruple => "$"
                 | ChemMol.Aromatic => "-,=,:"
                 | _ => "~")
        in
          base ^ ringSuffix
        end

      val rootOpt =
        let
          fun findR a =
            if a >= n0 then NONE
            else if Vector.sub (subAtoms, a) then SOME a
            else findR (a + 1)
        in
          findR 0
        end
    in
      case rootOpt of
        NONE => ""
      | SOME root =>
          let
            val visited = Array.array (n0, false)
            val bondSeen = Array.array (m0, false)
            val childrenOf : (int * int) list array = Array.array (n0, [])
            val openingsAt : (int * int) list array = Array.array (n0, [])
            val closingsAt : (int * int) list array = Array.array (n0, [])

            fun subNbrs u =
              List.filter (fn (v, b) =>
                Vector.sub (subAtoms, v) andalso Vector.sub (subEdges, b))
                (ChemMol.neighbors (mol0, u))

            val () = Array.update (visited, root, true)
            val stk = ref [(root, subNbrs root)]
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
                          Array.update (childrenOf, u, Array.sub (childrenOf, u) @ [(v, b)]);
                          stk := (v, subNbrs v) :: !stk;
                          step ())
                       else
                         (Array.update (bondSeen, b, true);
                          Array.update (openingsAt, v, Array.sub (openingsAt, v) @ [(u, b)]);
                          Array.update (closingsAt, u, Array.sub (closingsAt, u) @ [(v, b)]);
                          step ()))
              in
                step ()
              end

            val nextRing = ref 1
            val ringNumOfBond = Array.array (m0, 0)

            fun fmtRingNum r =
              if r <= 9 then Int.toString r
              else if r <= 99 then "%" ^ Int.toString r
              else "%(" ^ Int.toString r ^ ")"

            fun emitTree (u : int, inBondOpt : int option, acc : string list) : string list =
              let
                val acc1 =
                  case inBondOpt of
                    NONE => acc
                  | SOME b => bondToken b :: acc
                val acc2 = atomToken u :: acc1
                val acc3 =
                  List.foldl (fn ((_, b), a) =>
                    let
                      val r = !nextRing
                      val () = nextRing := r + 1
                      val () = Array.update (ringNumOfBond, b, r)
                    in
                      fmtRingNum r :: bondToken b :: a
                    end) acc2 (Array.sub (openingsAt, u))
                val acc4 =
                  List.foldl (fn ((_, b), a) =>
                    let val r = Array.sub (ringNumOfBond, b)
                    in fmtRingNum r :: a
                    end) acc3 (Array.sub (closingsAt, u))
                val chs = Array.sub (childrenOf, u)
              in
                case List.rev chs of
                  [] => acc4
                | (lastCh, lastB) :: revBranches =>
                    let
                      val branches = List.rev revBranches
                      val acc5 =
                        List.foldl (fn ((ch, cb), a) =>
                          let val a' = emitTree (ch, SOME cb, "(" :: a)
                          in ")" :: a'
                          end) acc4 branches
                    in
                      emitTree (lastCh, SOME lastB, acc5)
                    end
              end
          in
            String.concat (List.rev (emitTree (root, NONE, [])))
          end
    end

  fun findMcs (opts : mcs_options) (mols : ChemMol.t list)
      : {numAtoms : int, numBonds : int, smarts : string, canceled : bool} =
    let
      val () = ChemLimits.validate (#limits opts)
    in
      case mols of
        [] => {numAtoms = 0, numBonds = 0, smarts = "", canceled = false}
      | _ =>
        if List.exists (fn m => ChemMol.atomCount m = 0) mols then
          {numAtoms = 0, numBonds = 0, smarts = "", canceled = false}
        else
          let
            val lim = #limits opts
            val preps0 = List.map (prepareTarget lim) mols
            val sortedPreps =
              ListSort.sort (fn (a, b) =>
                case Int.compare (#n a, #n b) of
                  EQUAL => Int.compare (#m a, #m b)
                | ord => ord) preps0
          in
            case sortedPreps of
              [] => {numAtoms = 0, numBonds = 0, smarts = "", canceled = false}
            | [p0] =>
                (* Single molecule: largest connected component *)
                let
                  val n0 = #n p0
                  val m0 = #m p0
                  val mol0 = #mol p0
                  val compCounts = Array.array (n0, 0)
                  val () = Vector.app (fn cid =>
                    Array.update (compCounts, cid, Array.sub (compCounts, cid) + 1)) (#compId p0)
                  val bestCid =
                    let
                      fun loop (c, bestC, bestCnt) =
                        if c >= n0 then bestC
                        else
                          let val cnt = Array.sub (compCounts, c)
                          in
                            if cnt > bestCnt then loop (c + 1, c, cnt)
                            else loop (c + 1, bestC, bestCnt)
                          end
                    in
                      loop (0, 0, 0)
                    end
                  val subA = Vector.tabulate (n0, fn a => Vector.sub (#compId p0, a) = bestCid)
                  val subB = Vector.tabulate (m0, fn b =>
                    let val bd = ChemMol.bond (mol0, b)
                    in Vector.sub (subA, #src bd) andalso Vector.sub (subA, #dst bd)
                    end)
                  val na = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 subA
                  val nb = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 subB
                  val sm = emitMcsSmarts (opts, p0, subA, subB)
                in
                  {numAtoms = na, numBonds = nb, smarts = sm, canceled = false}
                end
            | p0 :: p1 :: extraPreps =>
                let
                  val n0 = #n p0
                  val m0 = #m p0
                  val mol0 = #mol p0
                  val n1 = #n p1
                  val mol1 = #mol p1

                  val states = ref 0
                  val maxStates = Int.max (1, #maxMcsStates lim)
                  val canceledRef = ref false

                  fun bumpState () =
                    (states := !states + 1;
                     if !states > maxStates then
                       (canceledRef := true; raise McsCanceled)
                     else ())

                  (* Precompute compatible target atoms in p1 for each u in p0 *)
                  val atomCands1 : int list vector =
                    Vector.tabulate (n0, fn u =>
                      let
                        fun collect (v, acc) =
                          if v < 0 then acc
                          else if mcsAtomCompat (opts, p0, u, p1, v) then collect (v - 1, v :: acc)
                          else collect (v - 1, acc)
                      in
                        collect (n1 - 1, [])
                      end)

                  (* Precompute compatible target atoms in extraPreps *)
                  val hasExtra = not (List.null extraPreps)
                  val hasCompatExtra : bool vector =
                    if not hasExtra then Vector.tabulate (n0, fn _ => true)
                    else
                      Vector.tabulate (n0, fn u =>
                        List.all (fn pk =>
                          let
                            val nk = #n pk
                            fun anyV v =
                              if v >= nk then false
                              else if mcsAtomCompat (opts, p0, u, pk, v) then true
                              else anyV (v + 1)
                          in
                            anyV 0
                          end) extraPreps)

                  val bestNumAtoms = ref 0
                  val bestNumBonds = ref 0
                  val bestAtoms = ref (Vector.tabulate (n0, fn _ => false))
                  val bestBonds = ref (Vector.tabulate (m0, fn _ => false))

                  (* Verify connected subgraph (subA, subE) embeds into every extra molecule *)
                  fun matchesAllExtras (activeA : bool array, activeE : bool array) : bool =
                    if not hasExtra then true
                    else
                      let
                        val subNodes =
                          let
                            fun lp (a, acc) =
                              if a < 0 then acc
                              else if Array.sub (activeA, a) then lp (a - 1, a :: acc)
                              else lp (a - 1, acc)
                          in
                            lp (n0 - 1, [])
                          end
                        val subArrMap = Array.array (n0, ~1)
                        val kSub = List.length subNodes
                        val () =
                          let
                            fun assign ([], _) = ()
                              | assign (x :: xs, i) = (Array.update (subArrMap, x, i); assign (xs, i + 1))
                          in
                            assign (subNodes, 0)
                          end
                        val origNodeOfSub = Vector.fromList subNodes
                        val subEdgesList =
                          let
                            fun lp (b, acc) =
                              if b < 0 then acc
                              else if Array.sub (activeE, b) then lp (b - 1, b :: acc)
                              else lp (b - 1, acc)
                          in
                            lp (m0 - 1, [])
                          end
                        val origBondOfSub = Vector.fromList subEdgesList
                        val subCsr = GraphCsr.fromEdgesUnweighted {
                          direction = GraphCsr.Undirected,
                          nodeCount = kSub,
                          edges = List.map (fn b =>
                            let val bd = ChemMol.bond (mol0, b)
                            in (Array.sub (subArrMap, #src bd), Array.sub (subArrMap, #dst bd))
                            end) subEdgesList
                        }
                        val subVw = GraphCsr.fullView subCsr
                      in
                        List.all (fn pk =>
                          let
                            val rem = Int.max (1, maxStates - !states)
                            val gLim : GraphLimits.limits = {
                              maxNodes = Int.max (#maxAtoms lim, Int.max (n0, #n pk)),
                              maxEdges = Int.max (#maxBonds lim, Int.max (m0, #m pk)),
                              maxCrossings = 0,
                              maxIsoStates = rem,
                              exactBudget = #exactBudget GraphLimits.defaultLimits
                            }
                            val vOpts : GraphIso.vf2_options = {
                              limits = gLim,
                              predicates = {
                                nodeMatch = SOME (fn (su, tv) =>
                                  (bumpState ();
                                   mcsAtomCompat (opts, p0, Vector.sub (origNodeOfSub, su), pk, tv))),
                                edgeMatch = SOME (fn (sb, tb) =>
                                  mcsBondCompat (opts, p0, Vector.sub (origBondOfSub, sb), pk, tb))
                              },
                              maxMatches = SOME 1
                            }
                            val res =
                              GraphIso.vf2SubgraphIso GraphIso.Monomorphic vOpts
                                (subVw, GraphCsr.fullView (#csr pk))
                              handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} =>
                                (canceledRef := true; raise McsCanceled)
                          in
                            not (List.null res)
                          end) extraPreps
                      end

                  val mapped0 = Array.array (n0, ~1)
                  val used1 = Array.array (n1, false)
                  val activeA = Array.array (n0, false)
                  val activeE = Array.array (m0, false)
                  val forbidden = Array.array (n0, false)
                  val excluded = Array.array (n0, false)

                  fun maybeRecordBest (curA : int, curB : int) : unit =
                    if curA > !bestNumAtoms orelse (curA = !bestNumAtoms andalso curB > !bestNumBonds) then
                      let
                        val ringOk =
                          if not (#completeRingsOnly opts) then true
                          else isRingComplete (p0, activeA, activeE)
                      in
                        if ringOk then
                          (bestNumAtoms := curA;
                           bestNumBonds := curB;
                           bestAtoms := Array.vector activeA;
                           bestBonds := Array.vector activeE)
                        else ()
                      end
                    else ()

                  (* Upper bound on reachable atoms & bonds from activeA *)
                  fun reachableUpperBound (curA : int, curB : int) : int * int =
                    let
                      val vis = Array.array (n0, false)
                      val q = DynArray.new (16, 0)
                      fun seed a =
                        if a >= n0 then ()
                        else
                          (if Array.sub (activeA, a) then
                             (Array.update (vis, a, true); DynArray.push (q, a))
                           else ();
                           seed (a + 1))
                      val () = seed 0
                      val extraA = ref 0
                      fun bfs h =
                        if h >= DynArray.length q then ()
                        else
                          let val u = DynArray.sub (q, h)
                          in
                            List.app (fn (v, _) =>
                              if not (Array.sub (vis, v))
                                 andalso not (Array.sub (forbidden, v))
                                 andalso not (Array.sub (excluded, v))
                                 andalso not (List.null (Vector.sub (atomCands1, v)))
                                 andalso Vector.sub (hasCompatExtra, v)
                              then
                                (Array.update (vis, v, true);
                                 extraA := !extraA + 1;
                                 DynArray.push (q, v))
                              else ()) (ChemMol.neighbors (mol0, u));
                            bfs (h + 1)
                          end
                      val () = bfs 0
                      val maxA = curA + !extraA
                      val remE = ref 0
                      fun countE b =
                        if b >= m0 then ()
                        else
                          (if not (Array.sub (activeE, b)) then
                             let val bd = ChemMol.bond (mol0, b)
                             in
                               if Array.sub (vis, #src bd) andalso Array.sub (vis, #dst bd) then
                                 remE := !remE + 1
                               else ()
                             end
                           else ();
                           countE (b + 1))
                      val () = countE 0
                    in
                      (maxA, curB + !remE)
                    end

                  fun validTargetCands (u : int) : (int * int list) list =
                    let
                      val mappedNbrs =
                        List.filter (fn (w, _) => Array.sub (activeA, w)) (ChemMol.neighbors (mol0, u))
                    in
                      case mappedNbrs of
                        [] => []
                      | _ =>
                          let
                            val candMap =
                              List.foldl (fn ((wx, bx), mp) =>
                                let val vwx = Array.sub (mapped0, wx)
                                in
                                  List.foldl (fn ((v, bvx), mAcc) =>
                                    if not (Array.sub (used1, v))
                                       andalso mcsAtomCompat (opts, p0, u, p1, v)
                                       andalso mcsBondCompat (opts, p0, bx, p1, bvx)
                                    then
                                      let
                                        val prev =
                                          case IntMap.find (mAcc, v) of
                                            SOME es => es
                                          | NONE => []
                                      in
                                        IntMap.insert (mAcc, v, bx :: prev)
                                      end
                                    else mAcc) mp (ChemMol.neighbors (mol1, vwx))
                                end) IntMap.empty mappedNbrs
                          in
                            IntMap.foldri (fn (v, es, acc) => (v, es) :: acc) [] candMap
                          end
                    end

                  fun pickNextFrontier () : (int * (int * int list) list) option =
                    let
                      fun scan (u, bestOpt) =
                        if u >= n0 then bestOpt
                        else if Array.sub (activeA, u) orelse Array.sub (forbidden, u)
                                orelse Array.sub (excluded, u)
                                orelse List.null (Vector.sub (atomCands1, u))
                                orelse not (Vector.sub (hasCompatExtra, u))
                        then scan (u + 1, bestOpt)
                        else
                          let
                            val hasActiveNbr =
                              List.exists (fn (w, _) => Array.sub (activeA, w))
                                (ChemMol.neighbors (mol0, u))
                          in
                            if not hasActiveNbr then scan (u + 1, bestOpt)
                            else
                              let
                                val cands = validTargetCands u
                                val cnt = List.length cands
                              in
                                if cnt = 0 then SOME (u, [], 0)
                                else
                                  case bestOpt of
                                    NONE => scan (u + 1, SOME (u, cands, cnt))
                                  | SOME (_, _, bestCnt) =>
                                      if cnt < bestCnt then scan (u + 1, SOME (u, cands, cnt))
                                      else scan (u + 1, bestOpt)
                              end
                          end
                    in
                      case scan (0, NONE) of
                        NONE => NONE
                      | SOME (u, cands, _) => SOME (u, cands)
                    end

                  fun search (curA : int, curB : int) : unit =
                    let
                      val () = bumpState ()
                    in
                      if !bestNumAtoms = n0 andalso !bestNumBonds = m0 then ()
                      else
                        let val (ubA, ubB) = reachableUpperBound (curA, curB)
                        in
                          if ubA < !bestNumAtoms orelse (ubA = !bestNumAtoms andalso ubB <= !bestNumBonds) then
                            ()
                          else
                            case pickNextFrontier () of
                              NONE => maybeRecordBest (curA, curB)
                            | SOME (u, cands) =>
                                (if not (List.null cands) then
                                   (* Branch 1: map u to each candidate v in p1 *)
                                   List.app (fn (v, closedEdges) =>
                                     if !bestNumAtoms = n0 andalso !bestNumBonds = m0 then ()
                                     else
                                       let
                                         val () = Array.update (mapped0, u, v)
                                         val () = Array.update (used1, v, true)
                                         val () = Array.update (activeA, u, true)
                                         val () = List.app (fn b => Array.update (activeE, b, true)) closedEdges
                                         val newA = curA + 1
                                         val newB = curB + List.length closedEdges
                                         val extraOk =
                                           if not hasExtra then true
                                           else matchesAllExtras (activeA, activeE)
                                       in
                                         if extraOk then
                                           (maybeRecordBest (newA, newB);
                                            search (newA, newB))
                                         else ();
                                         List.app (fn b => Array.update (activeE, b, false)) closedEdges;
                                         Array.update (activeA, u, false);
                                         Array.update (used1, v, false);
                                         Array.update (mapped0, u, ~1)
                                       end) cands
                                 else ();
                                 (* Branch 2: exclude u from this connected subgraph *)
                                 if !bestNumAtoms = n0 andalso !bestNumBonds = m0 then ()
                                 else
                                   let
                                     val () = Array.update (excluded, u, true)
                                     val () = search (curA, curB)
                                     val () = Array.update (excluded, u, false)
                                   in
                                     ()
                                   end)
                        end
                    end

                  (* Order root atoms by ascending candidate count for faster pruning *)
                  val rootOrder =
                    ListSort.sort (fn (u1, u2) =>
                      Int.compare (List.length (Vector.sub (atomCands1, u1)),
                                   List.length (Vector.sub (atomCands1, u2))))
                      (List.tabulate (n0, fn i => i))

                  fun runRoots [] = ()
                    | runRoots (u0 :: rest) =
                        if !bestNumAtoms = n0 andalso !bestNumBonds = m0 then ()
                        else
                          let
                            val cands0 = Vector.sub (atomCands1, u0)
                          in
                            if not (List.null cands0) andalso Vector.sub (hasCompatExtra, u0) then
                              (List.app (fn v0 =>
                                 if !bestNumAtoms = n0 andalso !bestNumBonds = m0 then ()
                                 else
                                   let
                                     val () = Array.update (mapped0, u0, v0)
                                     val () = Array.update (used1, v0, true)
                                     val () = Array.update (activeA, u0, true)
                                     val ok =
                                       if not hasExtra then true
                                       else matchesAllExtras (activeA, activeE)
                                   in
                                     if ok then
                                       (maybeRecordBest (1, 0);
                                        search (1, 0))
                                     else ();
                                     Array.update (activeA, u0, false);
                                     Array.update (used1, v0, false);
                                     Array.update (mapped0, u0, ~1)
                                   end) cands0;
                               Array.update (forbidden, u0, true);
                               runRoots rest)
                            else
                              (Array.update (forbidden, u0, true);
                               runRoots rest)
                          end

                  val () = runRoots rootOrder handle McsCanceled => ()
                  val sm =
                    if !bestNumAtoms = 0 then ""
                    else emitMcsSmarts (opts, p0, !bestAtoms, !bestBonds)
                in
                  {
                    numAtoms = !bestNumAtoms,
                    numBonds = !bestNumBonds,
                    smarts = sm,
                    canceled = !canceledRef
                  }
                end
          end
    end
end
