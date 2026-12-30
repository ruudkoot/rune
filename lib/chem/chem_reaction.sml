(* Chemical reactions, Reaction SMILES/SMIRKS parsing and execution, MDL RXN
   V2000/V3000 and RDfile codecs, and exact `Rational.t` stoichiometric
   equation balancing.

   Implements: CHEM_REACTION *)
structure ChemReaction :> CHEM_REACTION =
struct
  (* ---- Template & Reaction Types ---- *)

  type tmpl_atom = {
    id : int,
    atomicNum : int,
    hasElement : bool,
    formalCharge : int,
    hasCharge : bool,
    isotope : int option,
    explicitH : int,
    hasExplicitH : bool,
    radicals : int,
    aromatic : bool,
    atomMap : int option,
    stereo : ChemMol.atom_stereo,
    ligOrder : int list,
    hasIncoming : bool
  }

  type tmpl_bond = {
    src : int,
    dst : int,
    order : ChemMol.bond_order,
    aromatic : bool,
    dir : ChemMol.bond_dir
  }

  type template = {
    raw : string,
    mol : ChemMol.t,
    atoms : tmpl_atom vector,
    bonds : tmpl_bond vector,
    mapToAtom : int IntMap.map
  }

  type reaction = {
    reactantMols : ChemMol.t list,
    agentMols : ChemMol.t list,
    productMols : ChemMol.t list,
    reactantSmarts : string list option,
    agentSmarts : string list option,
    productSmarts : string list option,
    propsList : (string * string) list,
    titleStr : string
  }

  (* ---- Small Helpers ---- *)

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"
  fun isUpper (c : char) : bool = c >= #"A" andalso c <= #"Z"
  fun isLower (c : char) : bool = c >= #"a" andalso c <= #"z"
  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun checkInputLimit (lim : ChemLimits.limits, s : string, code : string) : unit =
    (ChemLimits.validate lim;
     if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
       ChemError.fail (ChemError.LimitExceeded, code,
         "input byte length exceeds maxInputBytes")
     else ())

  fun flipTetra (ChemMol.TetraCW) = ChemMol.TetraCCW
    | flipTetra (ChemMol.TetraCCW) = ChemMol.TetraCW
    | flipTetra st = st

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

  fun sanitizeMolSafe (lim : ChemLimits.limits, mol : ChemMol.t) : ChemMol.t =
    ChemPerceive.sanitize {
      aromaticity = ChemMol.AromaticityRdkit,
      assignCip = true,
      kekulizeCheck = true,
      limits = lim
    } mol

  (* ---- Template Parser (SMARTS & SMILES components) ---- *)

  datatype tatom_expr =
      TAElem of int * bool option
    | TAWild
    | TAArom
    | TAAliph
    | TACharge of int
    | TAIsotope of int
    | TATotalH of int
    | TAChirality of ChemMol.atom_stereo
    | TANot of tatom_expr
    | TAAnd of tatom_expr * tatom_expr
    | TAOr of tatom_expr * tatom_expr
    | TAOther

  datatype tbond_kind =
      TBImplicit
    | TBOrder of ChemMol.bond_order
    | TBDir of ChemMol.bond_dir

  fun isBondStartChar (c : char) : bool =
    c = #"-" orelse c = #"=" orelse c = #"#" orelse c = #"$"
    orelse c = #":" orelse c = #"~" orelse c = #"@" orelse c = #"/"
    orelse c = #"\\" orelse c = #"!"

  fun extractTemplateAtomProps (expr : tatom_expr) : {
    atomicNum : int,
    hasElement : bool,
    formalCharge : int,
    hasCharge : bool,
    isotope : int option,
    explicitH : int,
    hasExplicitH : bool,
    aromatic : bool,
    stereo : ChemMol.atom_stereo
  } =
    let
      val zRef = ref (~1)
      val hasElemRef = ref false
      val aromRef = ref false
      val chgRef = ref 0
      val hasChgRef = ref false
      val isoRef = ref (NONE : int option)
      val expHRef = ref 0
      val hasHRef = ref false
      val stereoRef = ref ChemMol.AtomStereoNone

      fun walk (e : tatom_expr, inOr : bool) : unit =
        case e of
          TAElem (z, aromOpt) =>
            (if !zRef < 0 then (zRef := z; hasElemRef := true) else ();
             case aromOpt of
               SOME b => if b then aromRef := true else ()
             | NONE => ())
        | TAWild =>
            if !zRef < 0 then (zRef := 0; hasElemRef := false) else ()
        | TAArom => aromRef := true
        | TAAliph => ()
        | TACharge q =>
            if not inOr andalso not (!hasChgRef) then (chgRef := q; hasChgRef := true)
            else ()
        | TAIsotope m =>
            if not inOr andalso not (Option.isSome (!isoRef)) andalso m > 0 then
              isoRef := SOME m
            else ()
        | TATotalH h =>
            if not inOr andalso not (!hasHRef) then (expHRef := h; hasHRef := true)
            else ()
        | TAChirality st =>
            if not inOr andalso !stereoRef = ChemMol.AtomStereoNone then stereoRef := st
            else ()
        | TANot _ => ()
        | TAAnd (a, b) => (walk (a, inOr); walk (b, inOr))
        | TAOr (a, _) => walk (a, true)
        | TAOther => ()

      val () = walk (expr, false)
      val zFinal =
        if !zRef >= 0 then !zRef
        else if !aromRef then 6
        else 0
      val hasElFinal = !hasElemRef
      val hasChgFinal = !hasChgRef orelse hasElFinal
    in
      {
        atomicNum = zFinal,
        hasElement = hasElFinal,
        formalCharge = !chgRef,
        hasCharge = hasChgFinal,
        isotope = !isoRef,
        explicitH = !expHRef,
        hasExplicitH = !hasHRef,
        aromatic = !aromRef,
        stereo = !stereoRef
      }
    end

  fun parseTemplate (lim : ChemLimits.limits, rawStr : string) : template =
    let
      val () = checkInputLimit (lim, rawStr, "RXN-TMPL-BYTES")
      val s = trim rawStr
      val nLen = String.size s
      val () =
        if nLen = 0 then
          ChemError.fail (ChemError.Syntax, "RXN-TMPL-EMPTY", "empty reaction component")
        else ()

      val maxAtoms = #maxAtoms lim
      val maxBonds = #maxBonds lim
      val maxDepth = #maxSmilesBranchDepth lim

      val atomInfos : {
        atomicNum : int,
        hasElement : bool,
        formalCharge : int,
        hasCharge : bool,
        isotope : int option,
        explicitH : int,
        hasExplicitH : bool,
        radicals : int,
        aromatic : bool,
        atomMap : int option,
        stereo : ChemMol.atom_stereo,
        hasH1 : bool
      } DynArray.t = DynArray.new (16, {
        atomicNum = 0, hasElement = false, formalCharge = 0, hasCharge = false,
        isotope = NONE, explicitH = 0, hasExplicitH = false, radicals = 0,
        aromatic = false, atomMap = NONE, stereo = ChemMol.AtomStereoNone,
        hasH1 = false
      })
      val ligOrders : int list DynArray.t = DynArray.new (16, [])
      val hasInFlags : bool DynArray.t = DynArray.new (16, false)
      val adjPairs : IntSet.set DynArray.t = DynArray.new (16, IntSet.empty)
      val bondList : (int * int * tbond_kind) DynArray.t =
        DynArray.new (16, (0, 0, TBImplicit))

      val nextSlotId = ref 100
      val slotToNbr : int IntMap.map ref = ref IntMap.empty

      fun appendLig (a : int, item : int) : unit =
        DynArray.update (ligOrders, a, DynArray.sub (ligOrders, a) @ [item])

      fun addAtom (info, hasIn : bool) =
        let val id = DynArray.length atomInfos
        in
          if id >= maxAtoms then
            ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-ATOMS",
              "reaction template atom count exceeds maxAtoms")
          else
            (DynArray.push (atomInfos, info);
             DynArray.push (ligOrders, []);
             DynArray.push (hasInFlags, hasIn);
             DynArray.push (adjPairs, IntSet.empty);
             id)
        end

      fun addBond (u : int, v : int, bk : tbond_kind) : unit =
        if u = v then
          ChemError.fail (ChemError.Syntax, "RXN-SELF-LOOP", "self-loop in reaction template")
        else if IntSet.member (DynArray.sub (adjPairs, u), v) then
          ChemError.fail (ChemError.Syntax, "RXN-PAR-BOND", "parallel bond in reaction template")
        else if DynArray.length bondList >= maxBonds then
          ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-BONDS",
            "reaction template bond count exceeds maxBonds")
        else
          (DynArray.update (adjPairs, u, IntSet.add (DynArray.sub (adjPairs, u), v));
           DynArray.update (adjPairs, v, IntSet.add (DynArray.sub (adjPairs, v), u));
           DynArray.push (bondList, (u, v, bk)))

      fun parseUint (idx : int, maxDigits : int) : int * int =
        let
          fun loop (i, k, acc) =
            if i < nLen andalso k < maxDigits andalso isDigit (String.sub (s, i)) then
              let val d = Char.ord (String.sub (s, i)) - Char.ord #"0"
              in
                if acc > 100000000 then
                  ChemError.fail (ChemError.Syntax, "RXN-INT-OVF", "integer overflow in template")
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

      fun findRecursiveEnd (idx : int) : int =
        let
          fun scan (i, parenDepth, inBrk, brkStack) =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "RXN-REC-UNCLOSED",
                "unclosed '$(' in reaction template")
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

      fun parseBracketAtom (startIdx : int) =
        let
          fun isEndOfAtomExpr i =
            if i >= nLen then true
            else
              let val c = String.sub (s, i)
              in c = #"]" orelse c = #":" orelse c = #";" orelse c = #","
              end

          fun parseAtomPrimary i =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "RXN-BRK-EOF", "unclosed '[' in template")
            else
              let val c = String.sub (s, i)
              in
                if c = #"*" then (TAWild, i + 1)
                else if c = #"#" then
                  if i + 1 < nLen andalso isDigit (String.sub (s, i + 1)) then
                    let val (z, j) = parseUint (i + 1, 3)
                    in
                      if z < 0 orelse z > ChemElement.maxAtomicNum then
                        ChemError.fail (ChemError.Valence, "RXN-Z",
                          "atomic number out of range: " ^ Int.toString z)
                      else (TAElem (z, NONE), j)
                    end
                  else ChemError.fail (ChemError.Syntax, "RXN-HASH", "expected atomic number after '#'")
                else if c = #"$" then
                  if i + 1 >= nLen orelse String.sub (s, i + 1) <> #"(" then
                    ChemError.fail (ChemError.Syntax, "RXN-DOLLAR", "expected '(' after '$'")
                  else
                    let val endJ = findRecursiveEnd (i + 2)
                    in (TAOther, endJ + 1)
                    end
                else if c = #"+" then
                  if i + 1 < nLen andalso isDigit (String.sub (s, i + 1)) then
                    let val (q, j) = parseUint (i + 1, 2)
                    in (TACharge q, j)
                    end
                  else
                    let
                      fun countP (j, acc) =
                        if j < nLen andalso String.sub (s, j) = #"+" andalso acc < 16 then
                          countP (j + 1, acc + 1)
                        else (acc, j)
                      val (q, j) = countP (i, 0)
                    in (TACharge q, j)
                    end
                else if c = #"-" then
                  if i + 1 < nLen andalso isDigit (String.sub (s, i + 1)) then
                    let val (q, j) = parseUint (i + 1, 2)
                    in (TACharge (~q), j)
                    end
                  else
                    let
                      fun countM (j, acc) =
                        if j < nLen andalso String.sub (s, j) = #"-" andalso acc < 16 then
                          countM (j + 1, acc + 1)
                        else (acc, j)
                      val (q, j) = countM (i, 0)
                    in (TACharge (~q), j)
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
                          else ChemError.fail (ChemError.Stereo, "RXN-TH", "invalid @TH index")
                        end
                      else if i + 3 < nLen andalso String.substring (s, i + 1, 2) = "AL" then
                        let val (n, j) = parseUint (i + 3, 2)
                        in (ChemMol.Allene n, j)
                        end
                      else if i + 3 < nLen andalso String.substring (s, i + 1, 2) = "SP" then
                        let val (n, j) = parseUint (i + 3, 2)
                        in (ChemMol.SquarePlanar n, j)
                        end
                      else if i + 3 < nLen andalso String.substring (s, i + 1, 2) = "TB" then
                        let val (n, j) = parseUint (i + 3, 2)
                        in (ChemMol.TrigonalBipyramidal n, j)
                        end
                      else if i + 3 < nLen andalso String.substring (s, i + 1, 2) = "OH" then
                        let val (n, j) = parseUint (i + 3, 2)
                        in (ChemMol.Octahedral n, j)
                        end
                      else (ChemMol.TetraCCW, i + 1)
                    val j1 = if j0 < nLen andalso String.sub (s, j0) = #"?" then j0 + 1 else j0
                  in
                    (TAChirality st, j1)
                  end
                else if isDigit c then
                  let val (m, j) = parseUint (i, 4)
                  in
                    if j < nLen andalso String.sub (s, j) = #"H"
                       andalso (j + 1 >= nLen
                                orelse (not (isLower (String.sub (s, j + 1)))
                                        andalso not (isDigit (String.sub (s, j + 1)))))
                    then (TAAnd (TAIsotope m, TAElem (1, SOME false)), j + 1)
                    else (TAIsotope m, j)
                  end
                else if isUpper c then
                  let
                    val twoOpt =
                      if i + 1 < nLen andalso isLower (String.sub (s, i + 1)) then
                        ChemElement.bySymbol (String.substring (s, i, 2))
                      else NONE
                  in
                    case twoOpt of
                      SOME elem => (TAElem (#atomicNum elem, SOME false), i + 2)
                    | NONE =>
                        (case c of
                           #"A" => (TAAliph, i + 1)
                         | #"D" =>
                             let val (_, j) = parseOptCount (i + 1, 1)
                             in (TAOther, j)
                             end
                         | #"H" =>
                             let val (h, j) = parseOptCount (i + 1, 1)
                             in (TATotalH h, j)
                             end
                         | #"R" =>
                             let val (_, j) = parseOptCountOpt (i + 1)
                             in (TAOther, j)
                             end
                         | #"X" =>
                             let val (_, j) = parseOptCount (i + 1, 1)
                             in (TAOther, j)
                             end
                         | _ =>
                             (case ChemElement.bySymbol (String.str c) of
                                SOME elem => (TAElem (#atomicNum elem, SOME false), i + 1)
                              | NONE =>
                                  ChemError.fail (ChemError.Syntax, "RXN-ATOM-PRIM",
                                    "unknown atom primitive '" ^ String.str c ^ "'")))
                  end
                else if isLower c then
                  (case c of
                     #"a" =>
                       if i + 1 < nLen andalso String.sub (s, i + 1) = #"s" then
                         (TAElem (33, SOME true), i + 2)
                       else (TAArom, i + 1)
                   | #"s" =>
                       if i + 1 < nLen andalso String.sub (s, i + 1) = #"e" then
                         (TAElem (34, SOME true), i + 2)
                       else (TAElem (16, SOME true), i + 1)
                   | #"b" => (TAElem (5, SOME true), i + 1)
                   | #"c" => (TAElem (6, SOME true), i + 1)
                   | #"n" => (TAElem (7, SOME true), i + 1)
                   | #"o" => (TAElem (8, SOME true), i + 1)
                   | #"p" => (TAElem (15, SOME true), i + 1)
                   | #"h" =>
                       let val (_, j) = parseOptCountOpt (i + 1)
                       in (TAOther, j)
                       end
                   | #"r" =>
                       let val (_, j) = parseOptCountOpt (i + 1)
                       in (TAOther, j)
                       end
                   | #"v" =>
                       let val (_, j) = parseOptCount (i + 1, 1)
                       in (TAOther, j)
                       end
                   | #"x" =>
                       let val (_, j) = parseOptCountOpt (i + 1)
                       in (TAOther, j)
                       end
                   | _ =>
                       ChemError.fail (ChemError.Syntax, "RXN-LOWER-PRIM",
                         "unknown lowercase primitive '" ^ String.str c ^ "'"))
                else
                  ChemError.fail (ChemError.Syntax, "RXN-BRK-TOK",
                    "unexpected char '" ^ String.str c ^ "' in bracket atom")
              end

          and parseAtomUnary i =
            let
              fun countNots (j, neg) =
                if j < nLen andalso String.sub (s, j) = #"!" then
                  countNots (j + 1, not neg)
                else (j, neg)
              val (j0, neg) = countNots (i, false)
              val (e, j1) = parseAtomPrimary j0
            in
              if neg then (TANot e, j1) else (e, j1)
            end

          and parseAtomAnd i =
            let
              val (first, i1) = parseAtomUnary i
              fun loop (acc, j) =
                if j >= nLen orelse isEndOfAtomExpr j then (acc, j)
                else if String.sub (s, j) = #"&" then
                  let val (rhs, k) = parseAtomUnary (j + 1)
                  in loop (TAAnd (acc, rhs), k)
                  end
                else
                  let val (rhs, k) = parseAtomUnary j
                  in loop (TAAnd (acc, rhs), k)
                  end
            in
              loop (first, i1)
            end

          and parseAtomOr i =
            let
              val (first, i1) = parseAtomAnd i
              fun loop (acc, j) =
                if j < nLen andalso String.sub (s, j) = #"," then
                  let val (rhs, k) = parseAtomAnd (j + 1)
                  in loop (TAOr (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end

          and parseAtomSemi i =
            let
              val (first, i1) = parseAtomOr i
              fun loop (acc, j) =
                if j < nLen andalso String.sub (s, j) = #";" then
                  let val (rhs, k) = parseAtomOr (j + 1)
                  in loop (TAAnd (acc, rhs), k)
                  end
                else (acc, j)
            in
              loop (first, i1)
            end

          val () =
            if startIdx >= nLen orelse String.sub (s, startIdx) = #"]" then
              ChemError.fail (ChemError.Syntax, "RXN-EMPTY-BRK", "empty '[]' in template")
            else ()
          val (expr, iAfterExpr) = parseAtomSemi startIdx
          val (amapOpt, iAfterMap) =
            if iAfterExpr < nLen andalso String.sub (s, iAfterExpr) = #":" then
              if iAfterExpr + 1 < nLen andalso isDigit (String.sub (s, iAfterExpr + 1)) then
                let val (m, j) = parseUint (iAfterExpr + 1, 8)
                in (SOME m, j)
                end
              else ChemError.fail (ChemError.Syntax, "RXN-AMAP", "expected digit after ':'")
            else (NONE, iAfterExpr)
          val () =
            if iAfterMap >= nLen orelse String.sub (s, iAfterMap) <> #"]" then
              ChemError.fail (ChemError.Syntax, "RXN-BRK-CLOSE",
                "expected ']' closing bracket atom")
            else ()
          val props = extractTemplateAtomProps expr
          val hasH1 = #hasExplicitH props andalso #explicitH props = 1
        in
          ({
            atomicNum = #atomicNum props,
            hasElement = #hasElement props,
            formalCharge = #formalCharge props,
            hasCharge = #hasCharge props,
            isotope = #isotope props,
            explicitH = #explicitH props,
            hasExplicitH = #hasExplicitH props,
            radicals = 0,
            aromatic = #aromatic props,
            atomMap = amapOpt,
            stereo = #stereo props,
            hasH1 = hasH1
          }, iAfterMap + 1)
        end

      fun parseOrganicAtom i =
        let
          val c = String.sub (s, i)
          val (z, hasEl, arom, nextI) =
            if c = #"*" then (0, false, false, i + 1)
            else if c = #"C" then
              if i + 1 < nLen andalso String.sub (s, i + 1) = #"l" then (17, true, false, i + 2)
              else (6, true, false, i + 1)
            else if c = #"B" then
              if i + 1 < nLen andalso String.sub (s, i + 1) = #"r" then (35, true, false, i + 2)
              else (5, true, false, i + 1)
            else
              case c of
                #"A" => (0, false, false, i + 1)
              | #"a" => (6, false, true, i + 1)
              | #"N" => (7, true, false, i + 1)
              | #"O" => (8, true, false, i + 1)
              | #"P" => (15, true, false, i + 1)
              | #"S" => (16, true, false, i + 1)
              | #"F" => (9, true, false, i + 1)
              | #"I" => (53, true, false, i + 1)
              | #"b" => (5, true, true, i + 1)
              | #"c" => (6, true, true, i + 1)
              | #"n" => (7, true, true, i + 1)
              | #"o" => (8, true, true, i + 1)
              | #"p" => (15, true, true, i + 1)
              | #"s" => (16, true, true, i + 1)
              | _ =>
                  ChemError.fail (ChemError.Syntax, "RXN-CHAR",
                    "unexpected character '" ^ String.str c ^ "' in reaction template")
        in
          ({
            atomicNum = z,
            hasElement = hasEl,
            formalCharge = 0,
            hasCharge = false,
            isotope = NONE,
            explicitH = 0,
            hasExplicitH = false,
            radicals = 0,
            aromatic = arom,
            atomMap = NONE,
            stereo = ChemMol.AtomStereoNone,
            hasH1 = false
          }, nextI)
        end

      fun parseBondExpr startIdx =
        let
          fun parseBondPrimary i =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "RXN-BOND-EOF", "dangling bond in template")
            else
              case String.sub (s, i) of
                #"-" => (TBOrder ChemMol.Single, i + 1)
              | #"=" => (TBOrder ChemMol.Double, i + 1)
              | #"#" => (TBOrder ChemMol.Triple, i + 1)
              | #"$" => (TBOrder ChemMol.Quadruple, i + 1)
              | #":" => (TBOrder ChemMol.Aromatic, i + 1)
              | #"~" => (TBOrder ChemMol.BondAny, i + 1)
              | #"@" => (TBImplicit, i + 1)
              | #"/" =>
                  let val j = if i + 1 < nLen andalso String.sub (s, i + 1) = #"?" then i + 2 else i + 1
                  in (TBDir ChemMol.DirUp, j)
                  end
              | #"\\" =>
                  let val j = if i + 1 < nLen andalso String.sub (s, i + 1) = #"?" then i + 2 else i + 1
                  in (TBDir ChemMol.DirDown, j)
                  end
              | c =>
                  ChemError.fail (ChemError.Syntax, "RXN-BOND-TOK",
                    "unexpected character '" ^ String.str c ^ "' in bond")

          and parseBondUnary i =
            let
              fun skipNots (j, sawNot) =
                if j < nLen andalso String.sub (s, j) = #"!" then
                  skipNots (j + 1, true)
                else (j, sawNot)
              val (j0, sawNot) = skipNots (i, false)
              val (e, j1) = parseBondPrimary j0
            in
              if sawNot then (TBImplicit, j1) else (e, j1)
            end

          and parseBondSeq i =
            let
              val (first, i1) = parseBondUnary i
              fun pick (TBImplicit, r) = r
                | pick (l, _) = l
              fun loop (acc, j) =
                if j >= nLen then (acc, j)
                else
                  let val c = String.sub (s, j)
                  in
                    if c = #"&" orelse c = #"," orelse c = #";" then
                      let val (rhs, k) = parseBondUnary (j + 1)
                      in loop (pick (acc, rhs), k)
                      end
                    else if isBondStartChar c then
                      let val (rhs, k) = parseBondUnary j
                      in loop (pick (acc, rhs), k)
                      end
                    else (acc, j)
                  end
            in
              loop (first, i1)
            end
        in
          parseBondSeq startIdx
        end

      type ring_open = {atom : int, slotId : int, bondOpt : tbond_kind option}
      val ringMap : ring_open IntMap.map ref = ref IntMap.empty

      fun parseSegment (startI : int, inGroup : bool) : int =
        let
          val branchStack : int option list ref = ref []
          fun loop (i : int, currAtom : int option, pendingBond : tbond_kind option) : int =
            if i >= nLen then
              if inGroup then
                ChemError.fail (ChemError.Syntax, "RXN-GROUP-EOF", "unclosed '(' in template")
              else if not (List.null (!branchStack)) then
                ChemError.fail (ChemError.Syntax, "RXN-BRANCH-EOF", "unclosed '(' in template")
              else if Option.isSome pendingBond then
                ChemError.fail (ChemError.Syntax, "RXN-TRAIL-BOND", "dangling bond in template")
              else i
            else
              let val c = String.sub (s, i)
              in
                if c = #"(" then
                  if not (Option.isSome currAtom) orelse Option.isSome pendingBond then
                    ChemError.fail (ChemError.Syntax, "RXN-LPAREN", "unexpected '(' in template")
                  else
                    let val depth = List.length (!branchStack) + 1
                    in
                      if depth > maxDepth then
                        ChemError.fail (ChemError.LimitExceeded, "RXN-BRANCH-DEPTH",
                          "branch depth exceeds maxSmilesBranchDepth")
                      else (branchStack := currAtom :: !branchStack; loop (i + 1, currAtom, NONE))
                    end
                else if c = #")" then
                  if Option.isSome pendingBond then
                    ChemError.fail (ChemError.Syntax, "RXN-RPAREN-BOND", "dangling bond before ')'")
                  else
                    (case !branchStack of
                       [] =>
                         if inGroup then
                           if not (Option.isSome currAtom) then
                             ChemError.fail (ChemError.Syntax, "RXN-EMPTY-GRP", "empty '()' in template")
                           else i + 1
                         else ChemError.fail (ChemError.Syntax, "RXN-RPAREN", "unmatched ')' in template")
                     | saved :: rest => (branchStack := rest; loop (i + 1, saved, NONE)))
                else if c = #"." then
                  if Option.isSome pendingBond orelse not (Option.isSome currAtom)
                     orelse not (List.null (!branchStack))
                  then ChemError.fail (ChemError.Syntax, "RXN-DOT", "invalid '.' in template")
                  else if inGroup then loop (i + 1, NONE, NONE)
                  else i
                else if isDigit c orelse c = #"%" then
                  (case currAtom of
                     NONE => ChemError.fail (ChemError.Syntax, "RXN-RING-NOATOM",
                       "ring digit without preceding atom")
                   | SOME u =>
                       let
                         val (rNum, nextI) =
                           if isDigit c then (Char.ord c - Char.ord #"0", i + 1)
                           else if i + 1 < nLen andalso String.sub (s, i + 1) = #"(" then
                             let val (num, j) = parseUint (i + 2, 6)
                             in
                               if j = i + 2 orelse j >= nLen orelse String.sub (s, j) <> #")" then
                                 ChemError.fail (ChemError.Syntax, "RXN-RING-PAREN", "malformed %(...) ring")
                               else (num, j + 1)
                             end
                           else if i + 2 < nLen andalso isDigit (String.sub (s, i + 1))
                                   andalso isDigit (String.sub (s, i + 2)) then
                             ((Char.ord (String.sub (s, i + 1)) - Char.ord #"0") * 10
                              + (Char.ord (String.sub (s, i + 2)) - Char.ord #"0"), i + 3)
                           else ChemError.fail (ChemError.Syntax, "RXN-RING-PCT", "malformed % ring")
                         val slot = ~100 - (!nextSlotId)
                         val () = nextSlotId := !nextSlotId + 1
                         val () = appendLig (u, slot)
                       in
                         case IntMap.find (!ringMap, rNum) of
                           NONE =>
                             (ringMap := IntMap.insert (!ringMap, rNum, {
                                atom = u, slotId = slot, bondOpt = pendingBond
                              });
                              loop (nextI, SOME u, NONE))
                         | SOME openEnt =>
                             let
                               val v = #atom openEnt
                               val (bk, dirFromOpen) =
                                 case (#bondOpt openEnt, pendingBond) of
                                   (NONE, NONE) => (TBImplicit, true)
                                 | (SOME b, NONE) => (b, true)
                                 | (NONE, SOME b) => (b, false)
                                 | (SOME (TBDir d1), SOME (TBDir d2)) =>
                                     if d1 = flipDir d2 then (TBDir d1, true)
                                     else ChemError.fail (ChemError.Stereo, "RXN-RING-DIR",
                                       "conflicting directional ring closure in template")
                                 | (SOME b1, SOME _) => (b1, true)
                             in
                               ringMap := IntMap.remove (!ringMap, rNum);
                               slotToNbr := IntMap.insert (!slotToNbr, #slotId openEnt, u);
                               slotToNbr := IntMap.insert (!slotToNbr, slot, v);
                               if dirFromOpen then addBond (v, u, bk)
                               else addBond (u, v, bk);
                               loop (nextI, SOME u, NONE)
                             end
                       end)
                else if isBondStartChar c then
                  if Option.isSome pendingBond orelse not (Option.isSome currAtom) then
                    ChemError.fail (ChemError.Syntax, "RXN-BOND-POS", "unexpected bond symbol")
                  else
                    let val (bk, nextI) = parseBondExpr i
                    in loop (nextI, currAtom, SOME bk)
                    end
                else
                  let
                    val (info, nextI) =
                      if c = #"[" then parseBracketAtom (i + 1)
                      else parseOrganicAtom i
                    val u = addAtom (info, Option.isSome currAtom)
                    val () =
                      case currAtom of
                        NONE => ()
                      | SOME prev =>
                          let val bk = Option.getOpt (pendingBond, TBImplicit)
                          in
                            appendLig (prev, u);
                            appendLig (u, prev);
                            addBond (prev, u, bk)
                          end
                    val () =
                      if #stereo info <> ChemMol.AtomStereoNone andalso #hasH1 info then
                        appendLig (u, ~1)
                      else ()
                  in
                    loop (nextI, SOME u, NONE)
                  end
              end
        in
          loop (startI, NONE, NONE)
        end

      fun parseTop i =
        if i >= nLen then ()
        else if String.sub (s, i) = #"(" then
          let val afterGrp = parseSegment (i + 1, true)
          in
            if afterGrp >= nLen then ()
            else if String.sub (s, afterGrp) = #"." then
              if afterGrp + 1 >= nLen then
                ChemError.fail (ChemError.Syntax, "RXN-DOT-END", "trailing '.' in template")
              else parseTop (afterGrp + 1)
            else ChemError.fail (ChemError.Syntax, "RXN-AFTER-GRP", "expected '.' after ')'")
          end
        else
          let val afterSeg = parseSegment (i, false)
          in
            if afterSeg >= nLen then ()
            else if String.sub (s, afterSeg) = #"." then
              if afterSeg + 1 >= nLen then
                ChemError.fail (ChemError.Syntax, "RXN-DOT-END", "trailing '.' in template")
              else parseTop (afterSeg + 1)
            else ChemError.fail (ChemError.Syntax, "RXN-TOP", "unexpected char in template")
          end

      val () = parseTop 0
      val () =
        if not (IntMap.isEmpty (!ringMap)) then
          ChemError.fail (ChemError.Syntax, "RXN-UNCLOSED-RING", "unclosed ring closure in template")
        else ()

      val kAtoms = DynArray.length atomInfos
      val kBonds = DynArray.length bondList

      (* Build adjacency for cycle check of implicit aromatic bonds *)
      val adjArr = Array.array (kAtoms, [] : (int * int) list)
      val () =
        let
          fun addE b =
            if b >= kBonds then ()
            else
              let val (u, v, _) = DynArray.sub (bondList, b)
              in
                Array.update (adjArr, u, (v, b) :: Array.sub (adjArr, u));
                Array.update (adjArr, v, (u, b) :: Array.sub (adjArr, v));
                addE (b + 1)
              end
        in
          addE 0
        end

      fun edgeInCycle (u : int, v : int, skipB : int) : bool =
        let
          val vis = Array.array (kAtoms, false)
          val q = DynArray.new (16, 0)
          val () = Array.update (vis, u, true)
          val () = DynArray.push (q, u)
          fun bfs h =
            if h >= DynArray.length q then false
            else
              let val x = DynArray.sub (q, h)
              in
                if x = v then true
                else
                  (List.app (fn (y, eb) =>
                    if eb <> skipB andalso not (Array.sub (vis, y)) then
                      (Array.update (vis, y, true); DynArray.push (q, y))
                    else ()) (Array.sub (adjArr, x));
                   bfs (h + 1))
              end
        in
          bfs 0
        end

      val resolvedBonds = Vector.tabulate (kBonds, fn b =>
        let
          val (u, v, bk) = DynArray.sub (bondList, b)
          val uArom = #aromatic (DynArray.sub (atomInfos, u))
          val vArom = #aromatic (DynArray.sub (atomInfos, v))
          val (ord, isAr, dir) =
            case bk of
              TBOrder ChemMol.Aromatic => (ChemMol.Aromatic, true, ChemMol.DirNone)
            | TBOrder ord => (ord, false, ChemMol.DirNone)
            | TBDir d => (ChemMol.Single, false, d)
            | TBImplicit =>
                if uArom andalso vArom andalso edgeInCycle (u, v, b) then
                  (ChemMol.Aromatic, true, ChemMol.DirNone)
                else (ChemMol.Single, false, ChemMol.DirNone)
        in
          {src = u, dst = v, order = ord, aromatic = isAr, dir = dir}
        end)

      val tAtoms = Vector.tabulate (kAtoms, fn a =>
        let
          val info = DynArray.sub (atomInfos, a)
          val rawLig = DynArray.sub (ligOrders, a)
          val resLig =
            List.map (fn x =>
              if x <= ~100 then
                case IntMap.find (!slotToNbr, x) of SOME v => v | NONE => x
              else x) rawLig
        in
          {
            id = a,
            atomicNum = #atomicNum info,
            hasElement = #hasElement info,
            formalCharge = #formalCharge info,
            hasCharge = #hasCharge info,
            isotope = #isotope info,
            explicitH = #explicitH info,
            hasExplicitH = #hasExplicitH info,
            radicals = #radicals info,
            aromatic = #aromatic info,
            atomMap = #atomMap info,
            stereo = #stereo info,
            ligOrder = resLig,
            hasIncoming = DynArray.sub (hasInFlags, a)
          }
        end)

      (* Build representative ChemMol.t *)
      val bld = ChemMol.Builder.new ()
      val () = Vector.app (fn ta =>
        ignore (ChemMol.Builder.addAtom (bld, {
          atomicNum = #atomicNum ta,
          formalCharge = #formalCharge ta,
          isotope = #isotope ta,
          explicitH = if #hasExplicitH ta then #explicitH ta else 0,
          implicitH = 0,
          radicals = #radicals ta,
          aromatic = #aromatic ta,
          hybridization = ChemMol.HybUnspecified,
          stereo = #stereo ta,
          cip = NONE,
          atomMap = #atomMap ta,
          props = []
        }))) tAtoms
      val () = Vector.app (fn tb =>
        ignore (ChemMol.Builder.addBond (bld, {
          src = #src tb,
          dst = #dst tb,
          order = #order tb,
          aromatic = #aromatic tb,
          conjugated = #aromatic tb,
          stereo = ChemMol.BondStereoNone,
          cip = NONE,
          dir = #dir tb,
          stereoAtoms = NONE
        }))) resolvedBonds

      val mol0 = ChemMol.Builder.freeze bld
      val bld2 = ChemMol.Builder.fromMol mol0
      val () =
        let
          fun fixStereo a =
            if a >= kAtoms then ()
            else
              let
                val ta = Vector.sub (tAtoms, a)
                val st = #stereo ta
              in
                if st = ChemMol.TetraCW orelse st = ChemMol.TetraCCW then
                  let
                    val molNbrs = List.map #1 (ChemMol.neighbors (mol0, a))
                    val molLigs = if List.length molNbrs = 3 then molNbrs @ [~1] else molNbrs
                    val tLigs0 = #ligOrder ta
                    val tLigs =
                      if List.length tLigs0 = 3 andalso #explicitH ta = 0 then
                        (case tLigs0 of
                           l0 :: restL =>
                             if #hasIncoming ta then l0 :: ~1 :: restL
                             else ~1 :: l0 :: restL
                         | [] => [])
                      else tLigs0
                    val st' =
                      if List.length tLigs = 4 andalso List.length molLigs = 4
                         andalso parityIsOdd (tLigs, molLigs)
                      then flipTetra st
                      else st
                    val at = ChemMol.atom (mol0, a)
                  in
                    ChemMol.Builder.setAtom (bld2, a, {
                      atomicNum = #atomicNum at, formalCharge = #formalCharge at,
                      isotope = #isotope at, explicitH = #explicitH at,
                      implicitH = #implicitH at, radicals = #radicals at,
                      aromatic = #aromatic at, hybridization = #hybridization at,
                      stereo = st', cip = #cip at, atomMap = #atomMap at,
                      props = #props at
                    })
                  end
                else ();
                fixStereo (a + 1)
              end
        in
          fixStereo 0
        end
      val molRep = ChemMol.Builder.freeze bld2

      val mapIdx =
        Vector.foldl (fn (ta, acc) =>
          case #atomMap ta of
            SOME m => IntMap.insert (acc, m, #id ta)
          | NONE => acc) IntMap.empty tAtoms
    in
      {
        raw = s,
        mol = molRep,
        atoms = tAtoms,
        bonds = resolvedBonds,
        mapToAtom = mapIdx
      }
    end

  fun molToSmarts (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then ""
      else
        let
          val visited = Array.array (n, false)
          val discTime = Array.array (n, ~1)
          val clock = ref 0
          val bondSeen = Array.array (m, false)
          val atomRingOpens = Array.array (n, [] : (int * ChemMol.bond) list)
          val atomRingCloses = Array.array (n, [] : (int * ChemMol.bond) list)
          val children = Array.array (n, [] : (int * int) list)
          val nextRing = ref 1

          fun dfsTree start =
            let
              val () = Array.update (visited, start, true)
              val () = Array.update (discTime, start, !clock)
              val () = clock := !clock + 1
              val stk = ref [(start, ChemMol.neighbors (mol, start))]
              fun step () =
                case !stk of
                  [] => ()
                | (_, []) :: rest => (stk := rest; step ())
                | (u, (v, b) :: nr) :: rest =>
                    (stk := (u, nr) :: rest;
                     if Array.sub (bondSeen, b) then step ()
                     else if not (Array.sub (visited, v)) then
                       (Array.update (bondSeen, b, true);
                        Array.update (visited, v, true);
                        Array.update (discTime, v, !clock);
                        clock := !clock + 1;
                        Array.update (children, u, (v, b) :: Array.sub (children, u));
                        stk := (v, ChemMol.neighbors (mol, v)) :: !stk;
                        step ())
                     else
                       let
                         val rNum = !nextRing
                         val () = nextRing := rNum + 1
                         val () = Array.update (bondSeen, b, true)
                         val bd = ChemMol.bond (mol, b)
                         val (anc, desc) =
                           if Array.sub (discTime, u) < Array.sub (discTime, v) then (u, v)
                           else (v, u)
                       in
                         Array.update (atomRingOpens, anc, (rNum, bd) :: Array.sub (atomRingOpens, anc));
                         Array.update (atomRingCloses, desc, (rNum, bd) :: Array.sub (atomRingCloses, desc));
                         step ()
                       end)
            in
              step ()
            end

          val rootsRev = ref []
          fun walkAll a =
            if a >= n then ()
            else
              (if not (Array.sub (visited, a)) then
                 (rootsRev := a :: !rootsRev; dfsTree a)
               else ();
               walkAll (a + 1))
          val () = walkAll 0

          fun fmtAtom a =
            let
              val at = ChemMol.atom (mol, a)
              val buf = CharBuf.new 16
              val () = CharBuf.pushChar (buf, #"[")
              val () =
                case #isotope at of
                  SOME iso => CharBuf.pushString (buf, Int.toString iso)
                | NONE => ()
              val z = #atomicNum at
              val () =
                if z > 0 then CharBuf.pushString (buf, "#" ^ Int.toString z)
                else CharBuf.pushChar (buf, #"*")
              val () =
                if #aromatic at then CharBuf.pushString (buf, ";a") else ()
              val () =
                if #explicitH at > 0 then
                  CharBuf.pushString (buf, ";H" ^ Int.toString (#explicitH at))
                else ()
              val q = #formalCharge at
              val () =
                if q > 0 then CharBuf.pushString (buf, ";+" ^ Int.toString q)
                else if q < 0 then CharBuf.pushString (buf, ";-" ^ Int.toString (~q))
                else ()
              val () =
                case #atomMap at of
                  SOME am => CharBuf.pushString (buf, ":" ^ Int.toString am)
                | NONE => ()
              val () = CharBuf.pushChar (buf, #"]")
            in
              CharBuf.toString buf
            end

          fun fmtBond (bd : ChemMol.bond) =
            if #aromatic bd orelse #order bd = ChemMol.Aromatic then ":"
            else
              case #order bd of
                ChemMol.Single => "-"
              | ChemMol.Double => "="
              | ChemMol.Triple => "#"
              | ChemMol.Quadruple => "$"
              | ChemMol.BondAny => "~"
              | _ => "-"

          fun fmtRingNum r =
            if r < 10 then Int.toString r
            else if r < 100 then "%" ^ Int.toString r
            else "%(" ^ Int.toString r ^ ")"

          val out = CharBuf.new 128
          fun emitSubtree u =
            (CharBuf.pushString (out, fmtAtom u);
             List.app (fn (rNum, _) => CharBuf.pushString (out, fmtRingNum rNum))
               (List.rev (Array.sub (atomRingCloses, u)));
             List.app (fn (rNum, bd) =>
               (CharBuf.pushString (out, fmtBond bd);
                CharBuf.pushString (out, fmtRingNum rNum)))
               (List.rev (Array.sub (atomRingOpens, u)));
             let
               val chs = List.rev (Array.sub (children, u))
               fun emitKids [] = ()
                 | emitKids [(v, b)] =
                     (CharBuf.pushString (out, fmtBond (ChemMol.bond (mol, b)));
                      emitSubtree v)
                 | emitKids ((v, b) :: rest) =
                     (CharBuf.pushChar (out, #"(");
                      CharBuf.pushString (out, fmtBond (ChemMol.bond (mol, b)));
                      emitSubtree v;
                      CharBuf.pushChar (out, #")");
                      emitKids rest)
             in
               emitKids chs
             end)

          val roots = List.rev (!rootsRev)
          fun emitComps [] = ()
            | emitComps [r] = emitSubtree r
            | emitComps (r :: rs) =
                (emitSubtree r; CharBuf.pushChar (out, #"."); emitComps rs)
        in
          emitComps roots;
          CharBuf.toString out
        end
    end

  fun molToTemplate (mol : ChemMol.t) : template =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val tAtoms = Vector.tabulate (n, fn a =>
        let
          val at = ChemMol.atom (mol, a)
          val nbrs = List.map #1 (ChemMol.neighbors (mol, a))
          val totH = #explicitH at + #implicitH at
          val ligs =
            if List.length nbrs = 3 andalso totH = 1 then nbrs @ [~1]
            else nbrs
        in
          {
            id = a,
            atomicNum = #atomicNum at,
            hasElement = #atomicNum at > 0,
            formalCharge = #formalCharge at,
            hasCharge = true,
            isotope = #isotope at,
            explicitH = #explicitH at,
            hasExplicitH = #explicitH at > 0,
            radicals = #radicals at,
            aromatic = #aromatic at,
            atomMap = #atomMap at,
            stereo = #stereo at,
            ligOrder = ligs,
            hasIncoming = true
          }
        end)
      val tBonds = Vector.tabulate (m, fn b =>
        let val bd = ChemMol.bond (mol, b)
        in
          {
            src = #src bd,
            dst = #dst bd,
            order = #order bd,
            aromatic = #aromatic bd,
            dir = #dir bd
          }
        end)
      val mapIdx =
        Vector.foldl (fn (ta, acc) =>
          case #atomMap ta of
            SOME am => IntMap.insert (acc, am, #id ta)
          | NONE => acc) IntMap.empty tAtoms
      val rawSmi = molToSmarts mol
    in
      {
        raw = rawSmi,
        mol = mol,
        atoms = tAtoms,
        bonds = tBonds,
        mapToAtom = mapIdx
      }
    end

  (* ---- Construction and Accessors ---- *)

  fun fromParts {reactants : ChemMol.t list,
                 agents : ChemMol.t list,
                 products : ChemMol.t list,
                 props : (string * string) list,
                 title : string} : reaction =
    {
      reactantMols = reactants,
      agentMols = agents,
      productMols = products,
      reactantSmarts = NONE,
      agentSmarts = NONE,
      productSmarts = NONE,
      propsList = props,
      titleStr = title
    }

  fun fromTemplates {reactants : ChemMol.t list,
                     agents : ChemMol.t list,
                     products : ChemMol.t list,
                     reactantSmarts : string list option,
                     agentSmarts : string list option,
                     productSmarts : string list option,
                     props : (string * string) list,
                     title : string} : reaction =
    {
      reactantMols = reactants,
      agentMols = agents,
      productMols = products,
      reactantSmarts = reactantSmarts,
      agentSmarts = agentSmarts,
      productSmarts = productSmarts,
      propsList = props,
      titleStr = title
    }

  fun templateSmarts (rxn : reaction) : {
    reactantSmarts : string list option,
    agentSmarts : string list option,
    productSmarts : string list option
  } =
    {
      reactantSmarts = #reactantSmarts rxn,
      agentSmarts = #agentSmarts rxn,
      productSmarts = #productSmarts rxn
    }

  fun templateMolFromSmarts (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    #mol (parseTemplate (lim, s))

  fun reactants (rxn : reaction) : ChemMol.t list = #reactantMols rxn
  fun agents (rxn : reaction) : ChemMol.t list = #agentMols rxn
  fun products (rxn : reaction) : ChemMol.t list = #productMols rxn
  fun props (rxn : reaction) : (string * string) list = #propsList rxn
  fun title (rxn : reaction) : string = #titleStr rxn

  (* ---- SMIRKS Reaction Execution Engine ---- *)

  fun kekulizeQuiet (mol : ChemMol.t) : ChemMol.t =
    let
      val m = ChemMol.bondCount mol
      fun hasArom b =
        if b >= m then false
        else if #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic then true
        else hasArom (b + 1)
    in
      if not (hasArom 0) then mol
      else
        ChemPerceive.kekulize {clearAromaticFlags = true} mol
        handle ChemError.Error _ => mol
    end

  fun ensureTargetSanitized (lim : ChemLimits.limits, mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized => sanitizeMolSafe (lim, mol)

  fun runReactants {limits : ChemLimits.limits, maxProducts : int}
                   (rxn : reaction)
                   (inputMols : ChemMol.t list) : ChemMol.t list list =
    let
      val () = ChemLimits.validate limits
      val () =
        if maxProducts < 0 then
          ChemError.fail (ChemError.Reaction, "RXN-MAX-PROD",
            "maxProducts must be non-negative")
        else ()
      val rTemplates : template list =
        case #reactantSmarts rxn of
          SOME ss => List.map (fn s => parseTemplate (limits, s)) ss
        | NONE => List.map molToTemplate (#reactantMols rxn)
      val pTemplates : template list =
        case #productSmarts rxn of
          SOME ss => List.map (fn s => parseTemplate (limits, s)) ss
        | NONE => List.map molToTemplate (#productMols rxn)
      val nR = List.length rTemplates
      val nP = List.length pTemplates
      val () =
        if nR = 0 orelse nP = 0 then
          ChemError.fail (ChemError.Reaction, "RXN-EMPTY-SIDE",
            "reaction must have at least one reactant and one product template")
        else if List.length inputMols <> nR then
          ChemError.fail (ChemError.Reaction, "RXN-INPUT-COUNT",
            "expected " ^ Int.toString nR ^ " reactants, got "
            ^ Int.toString (List.length inputMols))
        else ()
      val () =
        List.app (fn m =>
          if ChemMol.atomCount m > #maxAtoms limits then
            ChemError.fail (ChemError.LimitExceeded, "RXN-INPUT-ATOMS",
              "reactant atom count exceeds maxAtoms")
          else if ChemMol.bondCount m > #maxBonds limits then
            ChemError.fail (ChemError.LimitExceeded, "RXN-INPUT-BONDS",
              "reactant bond count exceeds maxBonds")
          else ()) inputMols
    in
      if maxProducts = 0 then []
      else
        let
          val targets = List.map (fn m => ensureTargetSanitized (limits, m)) inputMols
          val kekTargets = Vector.fromList (List.map kekulizeQuiet targets)
          val sanTargets = Vector.fromList targets
          val rTmplVec = Vector.fromList rTemplates
          val pTmplVec = Vector.fromList pTemplates

          (* Validate reactant atom-map uniqueness across all reactant templates *)
          val allReactantMaps =
            Vector.foldl (fn (rT, s) =>
              Vector.foldl (fn (ta, acc) =>
                case #atomMap ta of
                  NONE => acc
                | SOME am =>
                    if IntSet.member (acc, am) then
                      ChemError.fail (ChemError.Reaction, "RXN-DUP-MAP",
                        "duplicate reactant atom map :" ^ Int.toString am)
                    else IntSet.add (acc, am)) s (#atoms rT)) IntSet.empty rTmplVec

          (* Match each reactant template *)
          val rMatchesList =
            List.tabulate (nR, fn rIdx =>
              let
                val rT = Vector.sub (rTmplVec, rIdx)
                val pat = ChemSmarts.compileWith limits (#raw rT)
              in
                ChemSmarts.matches (pat, Vector.sub (sanTargets, rIdx))
              end)
        in
          if List.exists List.null rMatchesList then []
          else
            let
              (* Precompute which product templates each atomMap appears in *)
              val mapToProdAtoms : (int * int) list IntMap.map =
                let
                  fun addP (pIdx, acc) =
                    if pIdx >= nP then acc
                    else
                      let
                        val pT = Vector.sub (pTmplVec, pIdx)
                        val acc' =
                          Vector.foldl (fn (ta, mAcc) =>
                            case #atomMap ta of
                              NONE => mAcc
                            | SOME am =>
                                let val prev = Option.getOpt (IntMap.find (mAcc, am), [])
                                in IntMap.insert (mAcc, am, (pIdx, #id ta) :: prev)
                                end) acc (#atoms pT)
                      in
                        addP (pIdx + 1, acc')
                      end
                in
                  addP (0, IntMap.empty)
                end

              (* Check that every mapped product atom exists in some reactant template *)
              val () =
                IntMap.appi (fn (am, _) =>
                  if not (IntSet.member (allReactantMaps, am)) then
                    ChemError.fail (ChemError.Reaction, "RXN-UNMAPPED-PROD",
                      "product atom map :" ^ Int.toString am ^ " not present in reactants")
                  else ()) mapToProdAtoms

              (* Enumerate bounded Cartesian product of matches *)
              fun buildOneProductSet (chosenMatches : ChemMol.atom_id list list) : ChemMol.t list =
                let
                  val matchVecs = Vector.fromList (List.map Vector.fromList chosenMatches)

                  (* Map: reactantIdx -> targetAtomId -> (queryAtomId, atomMap option) *)
                  val targetMatchInfo : (int * int option) IntMap.map array =
                    Array.tabulate (nR, fn rIdx =>
                      let
                        val rT = Vector.sub (rTmplVec, rIdx)
                        val mVec = Vector.sub (matchVecs, rIdx)
                        val k = Vector.length mVec
                        fun go (q, acc) =
                          if q >= k then acc
                          else
                            let
                              val t = Vector.sub (mVec, q)
                              val am = #atomMap (Vector.sub (#atoms rT, q))
                            in
                              go (q + 1, IntMap.insert (acc, t, (q, am)))
                            end
                      in
                        go (0, IntMap.empty)
                      end)

                  (* Map: atomMap -> (rIdx, targetAtomId, queryAtomId) *)
                  val mapToReactant : (int * int * int) IntMap.map =
                    let
                      fun goR (rIdx, acc) =
                        if rIdx >= nR then acc
                        else
                          let
                            val rT = Vector.sub (rTmplVec, rIdx)
                            val mVec = Vector.sub (matchVecs, rIdx)
                            val k = Vector.length mVec
                            fun goQ (q, mAcc) =
                              if q >= k then mAcc
                              else
                                case #atomMap (Vector.sub (#atoms rT, q)) of
                                  NONE => goQ (q + 1, mAcc)
                                | SOME am =>
                                    goQ (q + 1, IntMap.insert (mAcc, am, (rIdx, Vector.sub (mVec, q), q)))
                          in
                            goR (rIdx + 1, goQ (0, acc))
                          end
                    in
                      goR (0, IntMap.empty)
                    end

                  (* For each reactant rIdx, find deleted target atoms and broken bonds *)
                  fun isRetainedMapped (rIdx : int, t : int) : bool =
                    case IntMap.find (Array.sub (targetMatchInfo, rIdx), t) of
                      SOME (_, SOME am) => Option.isSome (IntMap.find (mapToProdAtoms, am))
                    | _ => false

                  fun isDeletedMatched (rIdx : int, t : int) : bool =
                    case IntMap.find (Array.sub (targetMatchInfo, rIdx), t) of
                      SOME _ => not (isRetainedMapped (rIdx, t))
                    | NONE => false

                  (* Determine if two product maps share a bond in any product template *)
                  fun prodTemplatesShareBond (am1 : int, am2 : int) : bool =
                    let
                      fun checkP pIdx =
                        if pIdx >= nP then false
                        else
                          let val pT = Vector.sub (pTmplVec, pIdx)
                          in
                            case (IntMap.find (#mapToAtom pT, am1),
                                  IntMap.find (#mapToAtom pT, am2)) of
                              (SOME q1, SOME q2) =>
                                Vector.exists (fn tb =>
                                  (#src tb = q1 andalso #dst tb = q2)
                                  orelse (#src tb = q2 andalso #dst tb = q1)) (#bonds pT)
                                orelse checkP (pIdx + 1)
                            | _ => checkP (pIdx + 1)
                          end
                    in
                      checkP 0
                    end

                  (* A bond in reactant rIdx is broken if both endpoints matched a bond in rTemplates[rIdx]
                     and they are NOT bonded in any product template *)
                  val brokenBondSets : IntSet.set array =
                    Array.tabulate (nR, fn rIdx =>
                      let
                        val rT = Vector.sub (rTmplVec, rIdx)
                        val rMol = Vector.sub (sanTargets, rIdx)
                        val mVec = Vector.sub (matchVecs, rIdx)
                        fun checkBond (tb : tmpl_bond, acc) =
                          let
                            val t1 = Vector.sub (mVec, #src tb)
                            val t2 = Vector.sub (mVec, #dst tb)
                            val am1Opt = #atomMap (Vector.sub (#atoms rT, #src tb))
                            val am2Opt = #atomMap (Vector.sub (#atoms rT, #dst tb))
                          in
                            case ChemMol.bondBetween (rMol, t1, t2) of
                              NONE => acc
                            | SOME rb =>
                                (case (am1Opt, am2Opt) of
                                   (SOME am1, SOME am2) =>
                                     if prodTemplatesShareBond (am1, am2) then acc
                                     else IntSet.add (acc, rb)
                                 | _ => IntSet.add (acc, rb))
                          end
                      in
                        Vector.foldl checkBond IntSet.empty (#bonds rT)
                      end)

                  fun buildSingleProduct (pIdx : int) : ChemMol.t =
                    let
                      val pT = Vector.sub (pTmplVec, pIdx)
                      val pAtoms = #atoms pT
                      val pBonds = #bonds pT
                      val kp = Vector.length pAtoms

                      (* Check whether a target atom (rIdx, t) belongs exclusively to another product *)
                      fun mappedOnlyToOtherProduct (rIdx : int, t : int) : bool =
                        case IntMap.find (Array.sub (targetMatchInfo, rIdx), t) of
                          SOME (_, SOME am) =>
                            (case IntMap.find (mapToProdAtoms, am) of
                               SOME owners => not (List.exists (fn (opIdx, _) => opIdx = pIdx) owners)
                             | NONE => false)
                        | _ => false

                      (* BFS from all mapped reactant atoms owned by pT to gather retained substituents *)
                      val visitedPerR : IntSet.set array = Array.array (nR, IntSet.empty)
                      val extraSubs : (int * int) list ref = ref []
                      val qBfs : (int * int) DynArray.t = DynArray.new (16, (0, 0))

                      val () =
                        Vector.app (fn pa =>
                          case #atomMap pa of
                            NONE => ()
                          | SOME am =>
                              case IntMap.find (mapToReactant, am) of
                                NONE => ()
                              | SOME (rIdx, t, _) =>
                                  if not (IntSet.member (Array.sub (visitedPerR, rIdx), t)) then
                                    (Array.update (visitedPerR, rIdx,
                                       IntSet.add (Array.sub (visitedPerR, rIdx), t));
                                     DynArray.push (qBfs, (rIdx, t)))
                                  else ()) pAtoms

                      val () =
                        let
                          fun step h =
                            if h >= DynArray.length qBfs then ()
                            else
                              let
                                val (rIdx, t) = DynArray.sub (qBfs, h)
                                val rMol = Vector.sub (sanTargets, rIdx)
                                val brkSet = Array.sub (brokenBondSets, rIdx)
                              in
                                List.app (fn (nbr, rb) =>
                                  if IntSet.member (brkSet, rb) then ()
                                  else if isDeletedMatched (rIdx, nbr) then ()
                                  else if mappedOnlyToOtherProduct (rIdx, nbr) then ()
                                  else if not (IntSet.member (Array.sub (visitedPerR, rIdx), nbr)) then
                                    (Array.update (visitedPerR, rIdx,
                                       IntSet.add (Array.sub (visitedPerR, rIdx), nbr));
                                     if not (Option.isSome (IntMap.find (#mapToAtom pT,
                                       case IntMap.find (Array.sub (targetMatchInfo, rIdx), nbr) of
                                         SOME (_, SOME am) => am
                                       | _ => ~999999)))
                                     then extraSubs := (rIdx, nbr) :: !extraSubs
                                     else ();
                                     DynArray.push (qBfs, (rIdx, nbr)))
                                  else ()) (ChemMol.neighbors (rMol, t));
                                step (h + 1)
                              end
                        in
                          step 0
                        end

                      val bld = ChemMol.Builder.new ()
                      val prodQToNew = Array.array (kp, ~1)
                      val targetToNew : int IntMap.map array = Array.array (nR, IntMap.empty)
                      val newToOrigin : {
                        fromTarget : (int * int) option,
                        fromProdQ : int option
                      } DynArray.t = DynArray.new (kp + List.length (!extraSubs), {
                        fromTarget = NONE, fromProdQ = NONE
                      })

                      (* 1. Add atoms from pT *)
                      val () =
                        Vector.appi (fn (qp, pa) =>
                          let
                            val originOpt =
                              case #atomMap pa of
                                NONE => NONE
                              | SOME am =>
                                  case IntMap.find (mapToReactant, am) of
                                    NONE => NONE
                                  | SOME (rIdx, t, _) => SOME (rIdx, t)
                            val newAtom : ChemMol.atom =
                              case originOpt of
                                NONE =>
                                  {
                                    atomicNum = #atomicNum pa,
                                    formalCharge = #formalCharge pa,
                                    isotope = #isotope pa,
                                    explicitH = if #hasExplicitH pa then #explicitH pa else 0,
                                    implicitH = 0,
                                    radicals = #radicals pa,
                                    aromatic = #aromatic pa,
                                    hybridization = ChemMol.HybUnspecified,
                                    stereo = ChemMol.AtomStereoNone,
                                    cip = NONE,
                                    atomMap = NONE,
                                    props = []
                                  }
                              | SOME (rIdx, t) =>
                                  let
                                    val rAt = ChemMol.atom (Vector.sub (kekTargets, rIdx), t)
                                    val z = if #hasElement pa then #atomicNum pa else #atomicNum rAt
                                    val q = if #hasCharge pa then #formalCharge pa else #formalCharge rAt
                                    val iso =
                                      case #isotope pa of
                                        SOME i => SOME i
                                      | NONE => #isotope rAt
                                    val arom = if #hasElement pa then #aromatic pa else #aromatic rAt
                                    val expH =
                                      if #hasExplicitH pa then #explicitH pa
                                      else if not (#hasElement pa) then #explicitH rAt
                                      else 0
                                  in
                                    {
                                      atomicNum = z,
                                      formalCharge = q,
                                      isotope = iso,
                                      explicitH = expH,
                                      implicitH = 0,
                                      radicals = if #hasElement pa then 0 else #radicals rAt,
                                      aromatic = arom,
                                      hybridization = ChemMol.HybUnspecified,
                                      stereo = ChemMol.AtomStereoNone,
                                      cip = NONE,
                                      atomMap = NONE,
                                      props = #props rAt
                                    }
                                  end
                            val newId = ChemMol.Builder.addAtom (bld, newAtom)
                          in
                            Array.update (prodQToNew, qp, newId);
                            DynArray.push (newToOrigin, {
                              fromTarget = originOpt,
                              fromProdQ = SOME qp
                            });
                            case originOpt of
                              SOME (rIdx, t) =>
                                Array.update (targetToNew, rIdx,
                                  IntMap.insert (Array.sub (targetToNew, rIdx), t, newId))
                            | NONE => ()
                          end) pAtoms

                      (* 2. Add unmatched retained substituent atoms *)
                      val () =
                        List.app (fn (rIdx, t) =>
                          case IntMap.find (Array.sub (targetToNew, rIdx), t) of
                            SOME _ => ()
                          | NONE =>
                              let
                                val rAt = ChemMol.atom (Vector.sub (kekTargets, rIdx), t)
                                val newId = ChemMol.Builder.addAtom (bld, {
                                  atomicNum = #atomicNum rAt,
                                  formalCharge = #formalCharge rAt,
                                  isotope = #isotope rAt,
                                  explicitH = #explicitH rAt,
                                  implicitH = 0,
                                  radicals = #radicals rAt,
                                  aromatic = #aromatic rAt,
                                  hybridization = ChemMol.HybUnspecified,
                                  stereo = ChemMol.AtomStereoNone,
                                  cip = NONE,
                                  atomMap = NONE,
                                  props = #props rAt
                                })
                              in
                                Array.update (targetToNew, rIdx,
                                  IntMap.insert (Array.sub (targetToNew, rIdx), t, newId));
                                DynArray.push (newToOrigin, {
                                  fromTarget = SOME (rIdx, t),
                                  fromProdQ = NONE
                                })
                              end) (List.rev (!extraSubs))

                      val nNew = DynArray.length newToOrigin
                      val addedEdgeSet : IntSet.set array = Array.array (nNew, IntSet.empty)

                      fun addUniqueBond (uNew : int, vNew : int, ord : ChemMol.bond_order,
                                         arom : bool, dir : ChemMol.bond_dir,
                                         st : ChemMol.bond_stereo,
                                         saOpt : (int * int) option) : unit =
                        if uNew = vNew then ()
                        else if IntSet.member (Array.sub (addedEdgeSet, uNew), vNew) then ()
                        else
                          (Array.update (addedEdgeSet, uNew,
                             IntSet.add (Array.sub (addedEdgeSet, uNew), vNew));
                           Array.update (addedEdgeSet, vNew,
                             IntSet.add (Array.sub (addedEdgeSet, vNew), uNew));
                           ignore (ChemMol.Builder.addBond (bld, {
                             src = uNew,
                             dst = vNew,
                             order = ord,
                             aromatic = arom,
                             conjugated = arom,
                             stereo = st,
                             cip = NONE,
                             dir = dir,
                             stereoAtoms = saOpt
                           })))

                      (* 3a. Add bonds from product template pT, preserving reactant E/Z and dir when unchanged *)
                      val prodAtomHasDir = Array.array (kp, false)
                      val () =
                        Vector.app (fn pb =>
                          if #dir pb <> ChemMol.DirNone then
                            (Array.update (prodAtomHasDir, #src pb, true);
                             Array.update (prodAtomHasDir, #dst pb, true))
                          else ()) pBonds
                      val () =
                        Vector.app (fn pb =>
                          let
                            val uNew = Array.sub (prodQToNew, #src pb)
                            val vNew = Array.sub (prodQToNew, #dst pb)
                            val origBondOpt =
                              case (DynArray.sub (newToOrigin, uNew),
                                    DynArray.sub (newToOrigin, vNew)) of
                                ({fromTarget = SOME (r1, t1), ...},
                                 {fromTarget = SOME (r2, t2), ...}) =>
                                  if r1 = r2 then
                                    (case ChemMol.bondBetween (Vector.sub (sanTargets, r1), t1, t2) of
                                       SOME rb => SOME (r1, t1, rb)
                                     | NONE => NONE)
                                  else NONE
                              | _ => NONE
                            val (ord, arom, dir', st', sa') =
                              case origBondOpt of
                                NONE =>
                                  let
                                    val ord0 = if #order pb = ChemMol.BondAny then ChemMol.Single else #order pb
                                  in
                                    (ord0, #aromatic pb, #dir pb, ChemMol.BondStereoNone, NONE)
                                  end
                              | SOME (r1, t1, rb) =>
                                  let
                                    val sanBd = ChemMol.bond (Vector.sub (sanTargets, r1), rb)
                                    val kekBd = ChemMol.bond (Vector.sub (kekTargets, r1), rb)
                                    val (ord0, arom0) =
                                      if #order pb = ChemMol.BondAny then
                                        (#order kekBd, #aromatic kekBd)
                                      else if #order pb = ChemMol.Aromatic
                                              andalso #order sanBd = ChemMol.Aromatic then
                                        let
                                          val paU = Vector.sub (pAtoms, #src pb)
                                          val paV = Vector.sub (pAtoms, #dst pb)
                                          val rAtU = ChemMol.atom (Vector.sub (sanTargets, r1), #src sanBd)
                                          val rAtV = ChemMol.atom (Vector.sub (sanTargets, r1), #dst sanBd)
                                          val (origU, origV) =
                                            if #src sanBd = t1 then (rAtU, rAtV) else (rAtV, rAtU)
                                          fun atomUnchanged (pa, origAt) =
                                            (not (#hasElement pa) orelse #atomicNum pa = #atomicNum origAt)
                                            andalso (not (#hasCharge pa) orelse #formalCharge pa = #formalCharge origAt)
                                            andalso (not (#hasExplicitH pa) orelse #explicitH pa = #explicitH origAt)
                                        in
                                          if atomUnchanged (paU, origU) andalso atomUnchanged (paV, origV) then
                                            (#order kekBd, #aromatic kekBd)
                                          else (#order pb, #aromatic pb)
                                        end
                                      else (#order pb, #aromatic pb)
                                    val sameOrd =
                                      #order pb = ChemMol.BondAny orelse #order pb = #order sanBd
                                    val dir0 =
                                      if #dir pb <> ChemMol.DirNone then #dir pb
                                      else if sameOrd andalso #dir sanBd <> ChemMol.DirNone then
                                        if #src sanBd = t1 then #dir sanBd
                                        else flipDir (#dir sanBd)
                                      else ChemMol.DirNone
                                    val (st0, sa0) =
                                      if ord0 = ChemMol.Double andalso #order sanBd = ChemMol.Double
                                         andalso not (Array.sub (prodAtomHasDir, #src pb))
                                         andalso not (Array.sub (prodAtomHasDir, #dst pb))
                                      then
                                        let val tMap = Array.sub (targetToNew, r1)
                                        in
                                          case #stereoAtoms sanBd of
                                            NONE => (ChemMol.BondStereoNone, NONE)
                                          | SOME (s1, s2) =>
                                              (case (IntMap.find (tMap, s1), IntMap.find (tMap, s2)) of
                                                 (SOME ns1, SOME ns2) => (#stereo sanBd, SOME (ns1, ns2))
                                               | _ => (ChemMol.BondStereoNone, NONE))
                                        end
                                      else (ChemMol.BondStereoNone, NONE)
                                  in
                                    (ord0, arom0, dir0, st0, sa0)
                                  end
                          in
                            addUniqueBond (uNew, vNew, ord, arom, dir', st', sa')
                          end) pBonds

                      (* 3b. Add retained bonds from reactants *)
                      val () =
                        let
                          fun addFromR rIdx =
                            if rIdx >= nR then ()
                            else
                              let
                                val rMol = Vector.sub (kekTargets, rIdx)
                                val mBonds = ChemMol.bondCount rMol
                                val brkSet = Array.sub (brokenBondSets, rIdx)
                                val tMap = Array.sub (targetToNew, rIdx)
                                fun goB b =
                                  if b >= mBonds then ()
                                  else if IntSet.member (brkSet, b) then goB (b + 1)
                                  else
                                    let val bd = ChemMol.bond (rMol, b)
                                    in
                                      case (IntMap.find (tMap, #src bd),
                                            IntMap.find (tMap, #dst bd)) of
                                        (SOME uNew, SOME vNew) =>
                                          let
                                            val saOpt =
                                              case #stereoAtoms bd of
                                                NONE => NONE
                                              | SOME (s1, s2) =>
                                                  (case (IntMap.find (tMap, s1),
                                                         IntMap.find (tMap, s2)) of
                                                     (SOME ns1, SOME ns2) => SOME (ns1, ns2)
                                                   | _ => NONE)
                                            val st =
                                              if Option.isSome saOpt then #stereo bd
                                              else ChemMol.BondStereoNone
                                          in
                                            addUniqueBond (uNew, vNew, #order bd, #aromatic bd,
                                              #dir bd, st, saOpt);
                                            goB (b + 1)
                                          end
                                      | _ => goB (b + 1)
                                    end
                              in
                                goB 0;
                                addFromR (rIdx + 1)
                              end
                        in
                          addFromR 0
                        end

                      val molPre = ChemMol.Builder.freeze bld

                      (* 4. Transfer / update tetrahedral stereochemistry *)
                      val bldSt = ChemMol.Builder.fromMol molPre
                      val () =
                        let
                          fun canHaveVirtual4th (aId : int) : bool =
                            let
                              val at = ChemMol.atom (molPre, aId)
                              val z = #atomicNum at
                              val q = #formalCharge at
                              val multCnt =
                                List.foldl (fn ((_, b), acc) =>
                                  let val ord = #order (ChemMol.bond (molPre, b))
                                  in
                                    if ord = ChemMol.Double orelse ord = ChemMol.Triple
                                       orelse ord = ChemMol.Quadruple orelse ord = ChemMol.Aromatic
                                    then acc + 1 else acc
                                  end) 0 (ChemMol.neighbors (molPre, aId))
                            in
                              if #aromatic at then false
                              else if multCnt = 0 then true
                              else (z = 16 orelse z = 34) andalso q = 0 andalso multCnt = 1
                            end

                          fun insertVirtualH (hasIn : bool, ligs : int list) : int list =
                            case ligs of
                              l0 :: restL => if hasIn then l0 :: ~1 :: restL else ~1 :: l0 :: restL
                            | [] => []

                          fun resolveStereo newA =
                            if newA >= nNew then ()
                            else
                              let
                                val {fromTarget, fromProdQ} = DynArray.sub (newToOrigin, newA)
                                val newNbrs = List.map #1 (ChemMol.neighbors (molPre, newA))
                                val newAt = ChemMol.atom (molPre, newA)
                                val newLigs =
                                  if List.length newNbrs = 3 andalso canHaveVirtual4th newA then
                                    newNbrs @ [~1]
                                  else newNbrs

                                fun transferOld (rIdx, oldT, oldSt, rMatchedMapOpt) =
                                  let
                                    val rMol = Vector.sub (sanTargets, rIdx)
                                    val tMap = Array.sub (targetToNew, rIdx)
                                    val oldNbrs = List.map #1 (ChemMol.neighbors (rMol, oldT))
                                    val oldLigs =
                                      if List.length oldNbrs = 3 then oldNbrs @ [~1]
                                      else oldNbrs
                                    (* Map retained neighbors; pair a single missing old neighbor with a single new neighbor *)
                                    val retainedSet =
                                      List.foldl (fn (x, s) =>
                                        if x < 0 then IntSet.add (s, ~1)
                                        else
                                          case IntMap.find (tMap, x) of
                                            SOME nx => IntSet.add (s, nx)
                                          | NONE => s) IntSet.empty oldLigs
                                    val missingInNew =
                                      List.filter (fn nx => not (IntSet.member (retainedSet, nx))) newLigs
                                    val mappedOld =
                                      let
                                        fun mapList ([], _) = []
                                          | mapList (x :: xs, remNew) =
                                              if x < 0 then
                                                if List.exists (fn nx => nx = ~1) newLigs then
                                                  ~1 :: mapList (xs, remNew)
                                                else
                                                  (case remNew of
                                                     nx :: r2 => nx :: mapList (xs, r2)
                                                   | [] => x :: mapList (xs, []))
                                              else
                                                (case IntMap.find (tMap, x) of
                                                   SOME nx =>
                                                     if List.exists (fn y => y = nx) newLigs then
                                                       nx :: mapList (xs, remNew)
                                                     else
                                                       (case remNew of
                                                          nx2 :: r2 => nx2 :: mapList (xs, r2)
                                                        | [] => ~99 :: mapList (xs, []))
                                                 | NONE =>
                                                     (case remNew of
                                                        nx2 :: r2 => nx2 :: mapList (xs, r2)
                                                      | [] => ~99 :: mapList (xs, [])))
                                      in
                                        mapList (oldLigs, missingInNew)
                                      end
                                    val () = ignore rMatchedMapOpt
                                  in
                                    if List.length mappedOld = 4 andalso List.length newLigs = 4
                                       andalso List.all (fn x => x >= ~1) mappedOld
                                    then
                                      if parityIsOdd (mappedOld, newLigs) then SOME (flipTetra oldSt)
                                      else SOME oldSt
                                    else NONE
                                  end

                                val finalSt =
                                  case (fromProdQ, fromTarget) of
                                    (SOME qp, SOME (rIdx, t)) =>
                                      let
                                        val pa = Vector.sub (pAtoms, qp)
                                        val pSt = #stereo pa
                                        val rMol = Vector.sub (sanTargets, rIdx)
                                        val oldSt = #stereo (ChemMol.atom (rMol, t))
                                      in
                                        if pSt = ChemMol.TetraCW orelse pSt = ChemMol.TetraCCW then
                                          let
                                            val mappedPLigs0 =
                                              List.map (fn lq =>
                                                if lq < 0 then ~1 else Array.sub (prodQToNew, lq))
                                                (#ligOrder pa)
                                            val mappedPLigs =
                                              if List.length mappedPLigs0 = 3 andalso List.length newLigs = 4
                                                 andalso List.exists (fn x => x = ~1) newLigs
                                                 andalso not (List.exists (fn x => x = ~1) mappedPLigs0)
                                              then insertVirtualH (#hasIncoming pa, mappedPLigs0)
                                              else mappedPLigs0
                                          in
                                            if List.length mappedPLigs = 4 andalso List.length newLigs = 4 then
                                              if parityIsOdd (mappedPLigs, newLigs) then flipTetra pSt
                                              else pSt
                                            else
                                              (* Partial product template with unmatched substituent *)
                                              if oldSt = ChemMol.TetraCW orelse oldSt = ChemMol.TetraCCW then
                                                (case transferOld (rIdx, t, oldSt, NONE) of
                                                   NONE =>
                                                     if List.length newLigs = 4 then pSt else ChemMol.AtomStereoNone
                                                 | SOME retSt =>
                                                     let
                                                       val rT = Vector.sub (rTmplVec, rIdx)
                                                       val rInfoOpt =
                                                         case IntMap.find (Array.sub (targetMatchInfo, rIdx), t) of
                                                           SOME (qr, _) =>
                                                             let
                                                               val ra = Vector.sub (#atoms rT, qr)
                                                               val rst = #stereo ra
                                                             in
                                                               if rst = ChemMol.TetraCW orelse rst = ChemMol.TetraCCW
                                                               then SOME (rst, #ligOrder ra) else NONE
                                                             end
                                                         | NONE => NONE
                                                     in
                                                       case rInfoOpt of
                                                         SOME (rSt, rLigQ) =>
                                                           let
                                                             val mVec = Vector.sub (matchVecs, rIdx)
                                                             val tMap = Array.sub (targetToNew, rIdx)
                                                             val retainedP =
                                                               List.foldl (fn (rq, s) =>
                                                                 if rq < 0 then IntSet.add (s, ~1)
                                                                 else
                                                                   case IntMap.find (tMap, Vector.sub (mVec, rq)) of
                                                                     SOME nx => IntSet.add (s, nx)
                                                                   | NONE => s) IntSet.empty rLigQ
                                                             val enteringP =
                                                               List.filter (fn px => not (IntSet.member (retainedP, px)))
                                                                 mappedPLigs
                                                             fun mapRLig ([], _) = []
                                                               | mapRLig (rq :: rs, remE) =
                                                                   if rq < 0 then
                                                                     if List.exists (fn px => px = ~1) mappedPLigs then
                                                                       ~1 :: mapRLig (rs, remE)
                                                                     else
                                                                       (case remE of
                                                                          e0 :: er => e0 :: mapRLig (rs, er)
                                                                        | [] => ~99 :: mapRLig (rs, []))
                                                                   else
                                                                     (case IntMap.find (tMap, Vector.sub (mVec, rq)) of
                                                                        SOME nx =>
                                                                          if List.exists (fn px => px = nx) mappedPLigs then
                                                                            nx :: mapRLig (rs, remE)
                                                                          else
                                                                            (case remE of
                                                                               e0 :: er => e0 :: mapRLig (rs, er)
                                                                             | [] => ~99 :: mapRLig (rs, []))
                                                                      | NONE =>
                                                                          (case remE of
                                                                             e0 :: er => e0 :: mapRLig (rs, er)
                                                                           | [] => ~99 :: mapRLig (rs, [])))
                                                             val mappedRLigs = mapRLig (rLigQ, enteringP)
                                                             val tmplPermFlip =
                                                               List.length mappedRLigs >= 2
                                                               andalso List.length mappedRLigs = List.length mappedPLigs
                                                               andalso List.all (fn x => x >= ~1) mappedRLigs
                                                               andalso parityIsOdd (mappedRLigs, mappedPLigs)
                                                             val shouldFlip = (rSt <> pSt) <> tmplPermFlip
                                                           in
                                                             if shouldFlip then flipTetra retSt else retSt
                                                           end
                                                       | NONE => retSt
                                                     end)
                                              else if List.length newLigs = 4 then pSt
                                              else ChemMol.AtomStereoNone
                                          end
                                        else if oldSt = ChemMol.TetraCW orelse oldSt = ChemMol.TetraCCW then
                                          Option.getOpt (transferOld (rIdx, t, oldSt, NONE), ChemMol.AtomStereoNone)
                                        else ChemMol.AtomStereoNone
                                      end
                                  | (SOME qp, NONE) =>
                                      let
                                        val pa = Vector.sub (pAtoms, qp)
                                        val pSt = #stereo pa
                                      in
                                        if pSt = ChemMol.TetraCW orelse pSt = ChemMol.TetraCCW then
                                          let
                                            val mappedPLigs0 =
                                              List.map (fn lq =>
                                                if lq < 0 then ~1 else Array.sub (prodQToNew, lq))
                                                (#ligOrder pa)
                                            val mappedPLigs =
                                              if List.length mappedPLigs0 = 3 andalso List.length newLigs = 4
                                                 andalso List.exists (fn x => x = ~1) newLigs
                                                 andalso not (List.exists (fn x => x = ~1) mappedPLigs0)
                                              then insertVirtualH (#hasIncoming pa, mappedPLigs0)
                                              else mappedPLigs0
                                          in
                                            if List.length mappedPLigs = 4 andalso List.length newLigs = 4 then
                                              if parityIsOdd (mappedPLigs, newLigs) then flipTetra pSt
                                              else pSt
                                            else if List.length newLigs = 4 then pSt
                                            else ChemMol.AtomStereoNone
                                          end
                                        else pSt
                                      end
                                  | (NONE, SOME (rIdx, t)) =>
                                      let
                                        val rMol = Vector.sub (sanTargets, rIdx)
                                        val oldSt = #stereo (ChemMol.atom (rMol, t))
                                      in
                                        if oldSt = ChemMol.TetraCW orelse oldSt = ChemMol.TetraCCW then
                                          Option.getOpt (transferOld (rIdx, t, oldSt, NONE), ChemMol.AtomStereoNone)
                                        else oldSt
                                      end
                                  | (NONE, NONE) => ChemMol.AtomStereoNone
                              in
                                if finalSt <> #stereo newAt then
                                  ChemMol.Builder.setAtom (bldSt, newA, {
                                    atomicNum = #atomicNum newAt,
                                    formalCharge = #formalCharge newAt,
                                    isotope = #isotope newAt,
                                    explicitH = #explicitH newAt,
                                    implicitH = #implicitH newAt,
                                    radicals = #radicals newAt,
                                    aromatic = #aromatic newAt,
                                    hybridization = #hybridization newAt,
                                    stereo = finalSt,
                                    cip = NONE,
                                    atomMap = #atomMap newAt,
                                    props = #props newAt
                                  })
                                else ();
                                resolveStereo (newA + 1)
                              end
                        in
                          resolveStereo 0
                        end
                      val molWithSt = ChemMol.Builder.freeze bldSt
                    in
                      sanitizeMolSafe (limits, molWithSt)
                    end
                in
                  List.tabulate (nP, buildSingleProduct)
                end

              val accRef = ref ([] : ChemMol.t list list)
              val countRef = ref 0
              val stateLimit = #maxMatchStates limits
              val statesChecked = ref 0

              fun enumCartesian ([], prefixRev) =
                    if !countRef >= maxProducts then ()
                    else
                      let
                        val () = statesChecked := !statesChecked + 1
                        val () =
                          if !statesChecked > stateLimit then
                            ChemError.fail (ChemError.LimitExceeded, "RXN-CARTESIAN-LIMIT",
                              "reaction product enumeration exceeded maxMatchStates")
                          else ()
                        val prods = buildOneProductSet (List.rev prefixRev)
                      in
                        accRef := prods :: !accRef;
                        countRef := !countRef + 1
                      end
                | enumCartesian (ms :: rest, prefixRev) =
                    let
                      fun loopM [] = ()
                        | loopM (m :: more) =
                            if !countRef >= maxProducts then ()
                            else (enumCartesian (rest, m :: prefixRev); loopM more)
                    in
                      loopM ms
                    end

              val () = enumCartesian (rMatchesList, [])
            in
              List.rev (!accRef)
            end
        end
    end

  (* ---- Exact Rational Stoichiometric Equation Balancer ---- *)

  fun balanceEquation {reactants : ChemElement.formula_counts list,
                       products : ChemElement.formula_counts list,
                       reactantCharges : int list,
                       productCharges : int list}
      : {reactantCoeffs : IntInf.int list, productCoeffs : IntInf.int list} =
    let
      val nR = List.length reactants
      val nP = List.length products
      val () =
        if nR = 0 orelse nP = 0 then
          ChemError.fail (ChemError.Reaction, "BAL-EMPTY",
            "reactants and products must both be non-empty")
        else if List.length reactantCharges <> nR orelse List.length productCharges <> nP then
          ChemError.fail (ChemError.Reaction, "BAL-CHARGE-LEN",
            "charge list length must match species count")
        else ()

      val nCols = nR + nP
      val speciesVec = Vector.fromList (reactants @ products)
      val chargeVec = Vector.fromList (reactantCharges @ productCharges)

      (* Validate elements/counts and collect distinct atomic numbers *)
      val elemSet = ref IntSet.empty
      val () =
        Vector.app (fn fc =>
          List.app (fn (z, cnt) =>
            if z < 0 orelse z > ChemElement.maxAtomicNum then
              ChemError.fail (ChemError.Reaction, "BAL-ELEM",
                "invalid atomic number " ^ Int.toString z)
            else if cnt < 0 then
              ChemError.fail (ChemError.Reaction, "BAL-NEG-CNT",
                "negative atom count in formula")
            else if cnt > 0 then
              elemSet := IntSet.add (!elemSet, z)
            else ()) fc) speciesVec

      val elems = IntSet.toList (!elemSet)
      val nElems = List.length elems
      val nRows = nElems + 1

      fun countElemIn (fc : ChemElement.formula_counts, targetZ : int) : IntInf.int =
        List.foldl (fn ((z, cnt), acc) =>
          if z = targetZ then IntInf.+ (acc, IntInf.fromInt cnt) else acc)
          (IntInf.fromInt 0) fc

      val elemArr = Array.fromList elems
      val matRows =
        Vector.tabulate (nRows, fn r =>
          Vector.tabulate (nCols, fn c =>
            let
              val sign = if c < nR then 1 else ~1
            in
              if r < nElems then
                let
                  val z = Array.sub (elemArr, r)
                  val cnt = countElemIn (Vector.sub (speciesVec, c), z)
                in
                  Rational.fromIntInf (IntInf.* (IntInf.fromInt sign, cnt))
                end
              else
                let val q = Vector.sub (chargeVec, c)
                in Rational.fromIntInf (IntInf.* (IntInf.fromInt sign, IntInf.fromInt q))
                end
            end))

      (* Exact RREF and right nullspace basis delegated to RatMat.rightKer *)
      val mat = RatMat.fromRows matRows
      val kerMat = RatMat.rightKer mat
      val nullity = RatMat.cols kerMat
      val () =
        if nullity = 0 then
          ChemError.fail (ChemError.Reaction, "BAL-IMPOSSIBLE",
            "no non-trivial stoichiometric solution exists")
        else if nullity <> 1 then
          ChemError.fail (ChemError.Reaction, "BAL-UNDERDETERMINED",
            "stoichiometric system is underdetermined with nullity " ^ Int.toString nullity)
        else ()

      val solVec = Vector.tabulate (nCols, fn c => RatMat.sub (kerMat, c, 0))
      val allPos = Vector.all (fn q => Rational.sign q > 0) solVec
      val allNeg = Vector.all (fn q => Rational.sign q < 0) solVec
      val () =
        if not allPos andalso not allNeg then
          ChemError.fail (ChemError.Reaction, "BAL-IMPOSSIBLE",
            "equation has no strictly positive stoichiometric solution")
        else ()
      val signedSol =
        if allNeg then Vector.map Rational.~ solVec else solVec

      val (intMat, _) = RatMat.clearDenom (RatMat.fromRows (Vector.fromList [signedSol]))
      val intSol = Vector.tabulate (nCols, fn c => IntMat.sub (intMat, 0, c))
      val commonGcd =
        Vector.foldl (fn (v, g) => Rational.gcd (g, v)) (Vector.sub (intSol, 0)) intSol
      val reducedSol =
        List.tabulate (nCols, fn c => IntInf.div (Vector.sub (intSol, c), commonGcd))

      fun splitAt (0, xs) = ([], xs)
        | splitAt (_, []) = ([], [])
        | splitAt (k, x :: xs) =
            let val (a, b) = splitAt (k - 1, xs)
            in (x :: a, b)
            end
      val (rCoeffs, pCoeffs) = splitAt (nR, reducedSol)
    in
      {reactantCoeffs = rCoeffs, productCoeffs = pCoeffs}
    end

  fun molFormulaCounts (mol0 : ChemMol.t) : ChemElement.formula_counts =
    let
      val mol =
        case ChemMol.sanitizeState mol0 of
          ChemMol.Sanitized _ => mol0
        | ChemMol.Unsanitized =>
            sanitizeMolSafe (ChemLimits.defaults, mol0)
            handle ChemError.Error _ => mol0
      val n = ChemMol.atomCount mol
      val countsMap : int IntMap.map ref = ref IntMap.empty
      fun addZ (z, cnt) =
        if cnt <= 0 then ()
        else
          let val prev = Option.getOpt (IntMap.find (!countsMap, z), 0)
          in countsMap := IntMap.insert (!countsMap, z, prev + cnt)
          end
      fun loop a =
        if a >= n then ()
        else
          let
            val at = ChemMol.atom (mol, a)
            val z = #atomicNum at
          in
            if z > 0 then addZ (z, 1) else ();
            addZ (1, #explicitH at + #implicitH at);
            loop (a + 1)
          end
    in
      loop 0;
      IntMap.foldri (fn (z, c, acc) => (z, c) :: acc) [] (!countsMap)
    end

  fun mergeFormulaCounts (fcs : ChemElement.formula_counts list) : ChemElement.formula_counts =
    let
      val m : int IntMap.map ref = ref IntMap.empty
      val () =
        List.app (fn fc =>
          List.app (fn (z, c) =>
            if c > 0 then
              m := IntMap.insert (!m, z, Option.getOpt (IntMap.find (!m, z), 0) + c)
            else ()) fc) fcs
    in
      IntMap.foldri (fn (z, c, acc) => (z, c) :: acc) [] (!m)
    end

  fun reactionMassSummary (rxn : reaction) : {
    reactantFormula : ChemElement.formula_counts,
    productFormula : ChemElement.formula_counts,
    reactantExactMass : real,
    productExactMass : real,
    atomEconomy : real
  } =
    let
      val rFc = mergeFormulaCounts (List.map molFormulaCounts (#reactantMols rxn))
      val pFc = mergeFormulaCounts (List.map molFormulaCounts (#productMols rxn))
      val rMass = ChemElement.exactMass rFc
      val pMass = ChemElement.exactMass pFc
      val econ = if rMass > 0.0 then (pMass / rMass) * 100.0 else 0.0
    in
      {
        reactantFormula = rFc,
        productFormula = pFc,
        reactantExactMass = rMass,
        productExactMass = pMass,
        atomEconomy = econ
      }
    end

  fun limitingReagent {stoichCoeffs : IntInf.int list,
                       molesAvailable : Rational.t list}
      : {limitingIndex : int, reactionExtent : Rational.t} =
    let
      val n = List.length stoichCoeffs
      val () =
        if n = 0 then
          ChemError.fail (ChemError.Reaction, "LIM-EMPTY",
            "stoichCoeffs must be non-empty")
        else if List.length molesAvailable <> n then
          ChemError.fail (ChemError.Reaction, "LIM-LEN",
            "stoichCoeffs and molesAvailable must have equal length")
        else ()
      val pairs = ListPair.zip (stoichCoeffs, molesAvailable)
      fun checkPair (c, m) =
        if IntInf.<= (c, IntInf.fromInt 0) then
          ChemError.fail (ChemError.Reaction, "LIM-COEFF",
            "stoichiometric coefficients must be strictly positive")
        else if Rational.sign m < 0 then
          ChemError.fail (ChemError.Reaction, "LIM-MOLES",
            "available moles must be non-negative")
        else Rational./ (m, Rational.fromIntInf c)
      val extents = List.map checkPair pairs
      fun findMin (_, [], bestIdx, bestExt) = {limitingIndex = bestIdx, reactionExtent = bestExt}
        | findMin (i, e :: es, bestIdx, bestExt) =
            if Rational.< (e, bestExt) then findMin (i + 1, es, i, e)
            else findMin (i + 1, es, bestIdx, bestExt)
    in
      case extents of
        e0 :: es => findMin (1, es, 0, e0)
      | [] => ChemError.fail (ChemError.Reaction, "LIM-EMPTY", "empty reactants")
    end
end
