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
    ligOrder : int list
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

  fun stripTrailingCr (s : string) : string =
    let val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\r" then
        String.substring (s, 0, n - 1)
      else s
    end

  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (stripTrailingCr (String.substring (s, start, n - start)) :: acc)
        else if String.sub (s, i) = #"\n" then
          let val ln = stripTrailingCr (String.substring (s, start, i - start))
          in go (i + 1, i + 1, ln :: acc)
          end
        else go (i + 1, start, acc)
    in
      go (0, 0, [])
    end

  fun sliceSafe (s : string, lo : int, hi : int) : string =
    let
      val n = String.size s
      val a = Int.max (0, Int.min (lo, n))
      val b = Int.max (a, Int.min (hi, n))
    in
      String.substring (s, a, b - a)
    end

  fun sliceTrim (s : string, lo : int, hi : int) : string =
    trim (sliceSafe (s, lo, hi))

  fun padLeft (width : int, s : string) : string =
    let val n = String.size s
    in
      if n >= width then s
      else String.implode (List.tabulate (width - n, fn _ => #" ")) ^ s
    end

  fun fmtIntWidth (width : int, n : int) : string =
    let
      val raw = Int.toString n
      val ascii = String.map (fn c => if c = #"~" then #"-" else c) raw
    in
      padLeft (width, ascii)
    end

  fun parseIntStrict (s : string, ctx : string) : int =
    let val t = trim s
    in
      case Int.fromString t of
        SOME v =>
          let
            val n = String.size t
            val start =
              if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+"
                                orelse String.sub (t, 0) = #"~") then 1
              else 0
            fun ok i =
              if i >= n then true
              else isDigit (String.sub (t, i)) andalso ok (i + 1)
          in
            if n > start andalso ok start then v
            else ChemError.fail (ChemError.Format, "RXN-INT",
              "invalid integer '" ^ s ^ "' in " ^ ctx)
          end
      | NONE => ChemError.fail (ChemError.Format, "RXN-INT",
          "invalid integer '" ^ s ^ "' in " ^ ctx)
    end

  fun checkInputLimit (lim : ChemLimits.limits, s : string, code : string) : unit =
    if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
      ChemError.fail (ChemError.LimitExceeded, code,
        "input byte length exceeds maxInputBytes")
    else ()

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
      val adjPairs : IntSet.set DynArray.t = DynArray.new (16, IntSet.empty)
      val bondList : (int * int * tbond_kind) DynArray.t =
        DynArray.new (16, (0, 0, TBImplicit))

      val nextSlotId = ref 100
      val slotToNbr : int IntMap.map ref = ref IntMap.empty

      fun appendLig (a : int, item : int) : unit =
        DynArray.update (ligOrders, a, DynArray.sub (ligOrders, a) @ [item])

      fun addAtom info =
        let val id = DynArray.length atomInfos
        in
          if id >= maxAtoms then
            ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-ATOMS",
              "reaction template atom count exceeds maxAtoms")
          else
            (DynArray.push (atomInfos, info);
             DynArray.push (ligOrders, []);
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
          fun scan (i, parenDepth, inBrk) =
            if i >= nLen then
              ChemError.fail (ChemError.Syntax, "RXN-REC-UNCLOSED",
                "unclosed '$(' in reaction template")
            else
              let val c = String.sub (s, i)
              in
                if inBrk then
                  if c = #"$" andalso i + 1 < nLen andalso String.sub (s, i + 1) = #"(" then
                    scan (i + 2, parenDepth + 1, false)
                  else if c = #"]" then
                    scan (i + 1, parenDepth, false)
                  else
                    scan (i + 1, parenDepth, true)
                else
                  if c = #"[" then scan (i + 1, parenDepth, true)
                  else if c = #"(" then scan (i + 1, parenDepth + 1, false)
                  else if c = #")" then
                    if parenDepth = 1 then i
                    else scan (i + 1, parenDepth - 1, false)
                  else scan (i + 1, parenDepth, false)
              end
        in
          scan (idx, 1, false)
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
            if i < nLen andalso String.sub (s, i) = #"!" then
              let val (e, j) = parseAtomUnary (i + 1)
              in (TANot e, j)
              end
            else parseAtomPrimary i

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
                #"N" => (7, true, false, i + 1)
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
            if i < nLen andalso String.sub (s, i) = #"!" then
              let val (_, j) = parseBondUnary (i + 1)
              in (TBImplicit, j)
              end
            else parseBondPrimary i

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
                               val bk =
                                 case (#bondOpt openEnt, pendingBond) of
                                   (NONE, NONE) => TBImplicit
                                 | (SOME b, NONE) => b
                                 | (NONE, SOME b) => b
                                 | (SOME b1, SOME _) => b1
                             in
                               ringMap := IntMap.remove (!ringMap, rNum);
                               slotToNbr := IntMap.insert (!slotToNbr, #slotId openEnt, u);
                               slotToNbr := IntMap.insert (!slotToNbr, slot, v);
                               addBond (v, u, bk);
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
                    val u = addAtom info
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
            ligOrder = resLig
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
                      if List.length tLigs0 = 3 andalso #explicitH ta = 0 then tLigs0 @ [~1]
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
            ligOrder = ligs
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
      val rawSmi = ChemSmiles.toSmiles {isomeric = true, canonical = false, kekule = false} mol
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

  fun reactants (rxn : reaction) : ChemMol.t list = #reactantMols rxn
  fun agents (rxn : reaction) : ChemMol.t list = #agentMols rxn
  fun products (rxn : reaction) : ChemMol.t list = #productMols rxn
  fun props (rxn : reaction) : (string * string) list = #propsList rxn
  fun title (rxn : reaction) : string = #titleStr rxn

  (* ---- Reaction SMILES / SMIRKS ---- *)

  fun splitTopLevelDots (s : string) : string list =
    let
      val t = trim s
      val n = String.size t
    in
      if n = 0 then []
      else
        let
          fun loop (i, paren, inBrk, start, acc) =
            if i >= n then
              let val seg = String.substring (t, start, n - start)
              in
                if seg = "" then
                  ChemError.fail (ChemError.Syntax, "RXN-DOT-TRAIL",
                    "trailing '.' in reaction component list")
                else List.rev (seg :: acc)
              end
            else
              let val c = String.sub (t, i)
              in
                if inBrk then
                  if c = #"]" then loop (i + 1, paren, false, start, acc)
                  else loop (i + 1, paren, true, start, acc)
                else if c = #"[" then loop (i + 1, paren, true, start, acc)
                else if c = #"(" then loop (i + 1, paren + 1, false, start, acc)
                else if c = #")" then loop (i + 1, Int.max (0, paren - 1), false, start, acc)
                else if c = #"." andalso paren = 0 then
                  let val seg = String.substring (t, start, i - start)
                  in
                    if seg = "" then
                      ChemError.fail (ChemError.Syntax, "RXN-DOT-EMPTY",
                        "empty component around '.' in reaction SMILES/SMIRKS")
                    else loop (i + 1, 0, false, i + 1, seg :: acc)
                  end
                else loop (i + 1, paren, false, start, acc)
              end
        in
          loop (0, 0, false, 0, [])
        end
    end

  fun splitReactionArrows (s : string) : string * string * string =
    let
      val n = String.size s
      fun findArrows (i, inBrk, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (s, i)
          in
            if inBrk then
              if c = #"]" then findArrows (i + 1, false, acc)
              else findArrows (i + 1, true, acc)
            else if c = #"[" then findArrows (i + 1, true, acc)
            else if c = #">" then findArrows (i + 1, false, i :: acc)
            else findArrows (i + 1, false, acc)
          end
    in
      case findArrows (0, false, []) of
        [p1, p2] =>
          (String.substring (s, 0, p1),
           String.substring (s, p1 + 1, p2 - p1 - 1),
           String.substring (s, p2 + 1, n - p2 - 1))
      | _ =>
          ChemError.fail (ChemError.Reaction, "RXN-SMIRKS-ARROWS",
            "Reaction SMILES/SMIRKS must contain exactly two '>' separators")
    end

  fun parseReactionComponent (lim : ChemLimits.limits, compStr : string) : ChemMol.t * string =
    let
      val c = trim compStr
      val tmpl = parseTemplate (lim, c)
      val smiOk =
        SOME (ChemSmiles.parseUnsanitized lim c)
        handle ChemError.Error _ => NONE
    in
      case smiOk of
        SOME m =>
          (ignore (ChemSmarts.compileWith lim c handle ChemError.Error _ => ChemSmarts.compile "*");
           (m, c))
      | NONE =>
          (ignore (ChemSmarts.compileWith lim c);
           (#mol tmpl, c))
    end

  fun parseSmirksWith (lim : ChemLimits.limits) (raw : string) : reaction =
    let
      val () = checkInputLimit (lim, raw, "RXN-SMIRKS-BYTES")
      val t = trim raw
      val n = String.size t
      val () =
        if n = 0 then
          ChemError.fail (ChemError.Syntax, "RXN-SMIRKS-EMPTY", "empty Reaction SMILES/SMIRKS")
        else ()
      fun findWs i =
        if i >= n then n
        else if isSpace (String.sub (t, i)) then i
        else findWs (i + 1)
      val coreEnd = findWs 0
      val coreStr = String.substring (t, 0, coreEnd)
      val tailStr = trim (String.substring (t, coreEnd, n - coreEnd))
      val (cxProps, titleStr) =
        if tailStr = "" then ([], "")
        else if String.sub (tailStr, 0) = #"|" then
          let
            val m = String.size tailStr
            fun findBar i =
              if i >= m then NONE
              else if String.sub (tailStr, i) = #"|" then SOME i
              else findBar (i + 1)
          in
            case findBar 1 of
              NONE =>
                ChemError.fail (ChemError.Syntax, "RXN-CX-UNCLOSED",
                  "unclosed '|' in CXSMILES reaction extension")
            | SOME endB =>
                let
                  val cxBody = String.substring (tailStr, 1, endB - 1)
                  val restT = trim (String.substring (tailStr, endB + 1, m - endB - 1))
                in
                  ([("cxsmiles", cxBody)], restT)
                end
          end
        else ([], tailStr)

      val (rPart, aPart, pPart) = splitReactionArrows coreStr
      val rComps = splitTopLevelDots rPart
      val aComps = splitTopLevelDots aPart
      val pComps = splitTopLevelDots pPart

      val rParsed = List.map (fn s => parseReactionComponent (lim, s)) rComps
      val aParsed = List.map (fn s => parseReactionComponent (lim, s)) aComps
      val pParsed = List.map (fn s => parseReactionComponent (lim, s)) pComps
    in
      {
        reactantMols = List.map #1 rParsed,
        agentMols = List.map #1 aParsed,
        productMols = List.map #1 pParsed,
        reactantSmarts = SOME (List.map #2 rParsed),
        agentSmarts = SOME (List.map #2 aParsed),
        productSmarts = SOME (List.map #2 pParsed),
        propsList = cxProps,
        titleStr = titleStr
      }
    end

  fun parseSmirks (s : string) : reaction =
    parseSmirksWith ChemLimits.defaults s

  fun toSmirks (rxn : reaction) : string =
    let
      fun molListToSmiles ms =
        List.map (ChemSmiles.toSmiles {isomeric = true, canonical = false, kekule = false}) ms
      val rStrs =
        case #reactantSmarts rxn of
          SOME ss => ss
        | NONE => molListToSmiles (#reactantMols rxn)
      val aStrs =
        case #agentSmarts rxn of
          SOME ss => ss
        | NONE => molListToSmiles (#agentMols rxn)
      val pStrs =
        case #productSmarts rxn of
          SOME ss => ss
        | NONE => molListToSmiles (#productMols rxn)
      val core =
        String.concatWith "." rStrs ^ ">" ^ String.concatWith "." aStrs ^ ">"
        ^ String.concatWith "." pStrs
      val cxSuffix =
        case List.find (fn (k, _) => k = "cxsmiles") (#propsList rxn) of
          SOME (_, cx) => if cx = "" then "" else " |" ^ cx ^ "|"
        | NONE => ""
    in
      core ^ cxSuffix
    end

  (* ---- MDL RXN V2000 & V3000 ---- *)

  fun sanitizeRxnTitle (s : string) : string =
    let val clean = String.map (fn c => if c = #"\n" orelse c = #"\r" then #" " else c) s
    in
      if String.size clean > 80 then String.substring (clean, 0, 80) else clean
    end

  fun toRxnV2000 (rxn : reaction) : string =
    let
      val rs = #reactantMols rxn
      val ps = #productMols rxn
      val ags = #agentMols rxn
      val nR = List.length rs
      val nP = List.length ps
      val nA = List.length ags
      val () =
        if nR > 999 orelse nP > 999 orelse nA > 999 then
          ChemError.fail (ChemError.Format, "RXN-V2000-LIMIT",
            "RXN V2000 supports at most 999 reactants, products, and agents")
        else ()
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "$RXN\n")
      val () = CharBuf.pushString (buf, sanitizeRxnTitle (#titleStr rxn) ^ "\n")
      val () = CharBuf.pushString (buf, "      RuneChem\n\n")
      val countsSuffix = if nA > 0 then fmtIntWidth (3, nA) else ""
      val () = CharBuf.pushString (buf,
        fmtIntWidth (3, nR) ^ fmtIntWidth (3, nP) ^ countsSuffix ^ "\n")
      fun emitMol m =
        (CharBuf.pushString (buf, "$MOL\n");
         CharBuf.pushString (buf, ChemMolFile.toMolV2000 m))
    in
      List.app emitMol rs;
      List.app emitMol ps;
      List.app emitMol ags;
      CharBuf.toString buf
    end

  fun extractV3000CtabLines (molStr : string) : string list =
    let
      val lines = splitLines molStr
      fun dropUntilCtab [] = []
        | dropUntilCtab (ln :: lns) =
            if String.isPrefix "M  V30 BEGIN CTAB" (trim ln) then ln :: lns
            else dropUntilCtab lns
      fun takeThroughEndCtab ([], acc) = List.rev acc
        | takeThroughEndCtab (ln :: lns, acc) =
            if String.isPrefix "M  V30 END CTAB" (trim ln) then List.rev (ln :: acc)
            else takeThroughEndCtab (lns, ln :: acc)
    in
      takeThroughEndCtab (dropUntilCtab lines, [])
    end

  fun toRxnV3000 (rxn : reaction) : string =
    let
      val rs = #reactantMols rxn
      val ps = #productMols rxn
      val ags = #agentMols rxn
      val nR = List.length rs
      val nP = List.length ps
      val nA = List.length ags
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "$RXN V3000\n")
      val () = CharBuf.pushString (buf, sanitizeRxnTitle (#titleStr rxn) ^ "\n")
      val () = CharBuf.pushString (buf, "      RuneChem\n\n")
      val agStr = if nA > 0 then " " ^ Int.toString nA else ""
      val () = CharBuf.pushString (buf,
        "M  V30 COUNTS " ^ Int.toString nR ^ " " ^ Int.toString nP ^ agStr ^ "\n")
      fun emitGroup (tag : string, ms : ChemMol.t list) : unit =
        (CharBuf.pushString (buf, "M  V30 BEGIN " ^ tag ^ "\n");
         List.app (fn m =>
           List.app (fn ln =>
             (CharBuf.pushString (buf, ln); CharBuf.pushChar (buf, #"\n")))
             (extractV3000CtabLines (ChemMolFile.toMolV3000 m))) ms;
         CharBuf.pushString (buf, "M  V30 END " ^ tag ^ "\n"))
    in
      emitGroup ("REACTANT", rs);
      emitGroup ("PRODUCT", ps);
      if nA > 0 then emitGroup ("AGENT", ags) else ();
      CharBuf.pushString (buf, "M  END\n");
      CharBuf.toString buf
    end

  fun splitFields (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun takeTok i = if i < n andalso not (isSpace (String.sub (s, i))) then takeTok (i + 1) else i
      fun go (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let val i1 = takeTok i0
            in go (i1, String.substring (s, i0, i1 - i0) :: acc)
            end
        end
    in
      go (0, [])
    end

  fun parseRxnV2000Lines (lim : ChemLimits.limits, titleStr : string,
                          countsLine : string, restLines : string list) : reaction =
    let
      val nR = parseIntStrict (sliceSafe (countsLine, 0, 3), "RXN V2000 reactant count")
      val nP = parseIntStrict (sliceSafe (countsLine, 3, 6), "RXN V2000 product count")
      val nA =
        let val sA = sliceTrim (countsLine, 6, 9)
        in if sA = "" then 0 else parseIntStrict (sA, "RXN V2000 agent count")
        end
      val () =
        if nR < 0 orelse nP < 0 orelse nA < 0 then
          ChemError.fail (ChemError.Format, "RXN-NEG-COUNTS",
            "negative component counts in RXN V2000")
        else if nR + nP + nA > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "RXN-MAX-COMPS",
            "RXN component count exceeds limits")
        else ()
      val totalNeeded = nR + nP + nA

      fun collectMolBlocks ([], curOpt, acc) =
            (case curOpt of
               NONE => List.rev acc
             | SOME cur => List.rev (String.concatWith "\n" (List.rev cur) ^ "\n" :: acc))
        | collectMolBlocks (ln :: lns, curOpt, acc) =
            if trim ln = "$MOL" then
              let
                val acc' =
                  case curOpt of
                    NONE => acc
                  | SOME cur => (String.concatWith "\n" (List.rev cur) ^ "\n") :: acc
              in
                collectMolBlocks (lns, SOME [], acc')
              end
            else
              case curOpt of
                NONE => collectMolBlocks (lns, NONE, acc)
              | SOME cur => collectMolBlocks (lns, SOME (ln :: cur), acc)

      val blocks = collectMolBlocks (restLines, NONE, [])
      val () =
        if List.length blocks <> totalNeeded then
          ChemError.fail (ChemError.Format, "RXN-MOL-COUNT",
            "expected " ^ Int.toString totalNeeded ^ " $MOL blocks in RXN, found "
            ^ Int.toString (List.length blocks))
        else ()

      val mols = List.map (ChemMolFile.parseMolWith lim) blocks
      fun takeN (0, xs) = ([], xs)
        | takeN (_, []) = ([], [])
        | takeN (k, x :: xs) =
            let val (a, b) = takeN (k - 1, xs)
            in (x :: a, b)
            end
      val (rMols, afterR) = takeN (nR, mols)
      val (pMols, aMols) = takeN (nP, afterR)
    in
      fromParts {
        reactants = rMols,
        agents = aMols,
        products = pMols,
        props = [],
        title = titleStr
      }
    end

  fun parseV3000CtabBlock (lim : ChemLimits.limits, ctabLines : string list) : ChemMol.t =
    let
      val hdr = "\n  RuneChem          2D\n\n  0  0  0     0  0            999 V3000\n"
      val body = String.concatWith "\n" ctabLines ^ "\nM  END\n"
    in
      ChemMolFile.parseMolWith lim (hdr ^ body)
    end

  fun parseRxnV3000Lines (lim : ChemLimits.limits, titleStr : string,
                          restLines : string list) : reaction =
    let
      datatype sec = Top | ReactSec | ProdSec | AgentSec
      val secRef = ref Top
      val inCtab = ref false
      val ctabLinesRev = ref ([] : string list)
      val rListRev = ref ([] : ChemMol.t list)
      val pListRev = ref ([] : ChemMol.t list)
      val aListRev = ref ([] : ChemMol.t list)
      val expectedCounts = ref (NONE : (int * int * int) option)

      fun joinContinuations ([], acc) = List.rev acc
        | joinContinuations (ln :: lns, acc) =
            let val t = trim ln
            in
              if String.isPrefix "M  V30 " t andalso String.isSuffix "-" t then
                let
                  val stem = String.substring (t, 0, String.size t - 1)
                  fun gather ([], cur) = (cur, [])
                    | gather (l2 :: rest2, cur) =
                        let val t2 = trim l2
                        in
                          if String.isPrefix "M  V30 " t2 then
                            let val body2 = String.substring (t2, 7, String.size t2 - 7)
                            in
                              if String.isSuffix "-" body2 then
                                gather (rest2, cur ^ String.substring (body2, 0, String.size body2 - 1))
                              else (cur ^ body2, rest2)
                            end
                          else (cur, l2 :: rest2)
                        end
                  val (joined, rem) = gather (lns, stem)
                in
                  joinContinuations (rem, joined :: acc)
                end
              else joinContinuations (lns, ln :: acc)
            end

      val lines = joinContinuations (restLines, [])
      val sawMend = ref false

      fun finishCtab () =
        let
          val m = parseV3000CtabBlock (lim, List.rev (!ctabLinesRev))
        in
          inCtab := false;
          ctabLinesRev := [];
          case !secRef of
            ReactSec => rListRev := m :: !rListRev
          | ProdSec => pListRev := m :: !pListRev
          | AgentSec => aListRev := m :: !aListRev
          | Top => ()
        end

      fun step ln =
        let val t = trim ln
        in
          if t = "M  END" then sawMend := true
          else if not (String.isPrefix "M  V30 " t) then ()
          else
            let
              val payload = trim (String.substring (t, 7, String.size t - 7))
              val toks = splitFields payload
            in
              if !inCtab then
                (ctabLinesRev := ln :: !ctabLinesRev;
                 case toks of
                   ["END", "CTAB"] => finishCtab ()
                 | _ => ())
              else
                case (!secRef, toks) of
                  (Top, "COUNTS" :: nrS :: npS :: restS) =>
                    let
                      val nr = parseIntStrict (nrS, "RXN V3000 reactants")
                      val np = parseIntStrict (npS, "RXN V3000 products")
                      val na =
                        case restS of
                          naS :: _ => parseIntStrict (naS, "RXN V3000 agents")
                        | [] => 0
                    in
                      if nr < 0 orelse np < 0 orelse na < 0 then
                        ChemError.fail (ChemError.Format, "RXN-V30-NEG",
                          "negative counts in RXN V3000")
                      else expectedCounts := SOME (nr, np, na)
                    end
                | (Top, ["BEGIN", "REACTANT"]) => secRef := ReactSec
                | (Top, ["BEGIN", "PRODUCT"]) => secRef := ProdSec
                | (Top, ["BEGIN", "AGENT"]) => secRef := AgentSec
                | (ReactSec, ["END", "REACTANT"]) => secRef := Top
                | (ProdSec, ["END", "PRODUCT"]) => secRef := Top
                | (AgentSec, ["END", "AGENT"]) => secRef := Top
                | (_, ["BEGIN", "CTAB"]) =>
                    (inCtab := true; ctabLinesRev := [ln])
                | _ => ()
            end
        end

      val () = List.app step lines
      val () =
        if !inCtab then
          ChemError.fail (ChemError.Format, "RXN-V30-TRUNC",
            "unterminated CTAB block in RXN V3000")
        else if not (!sawMend) then
          ChemError.fail (ChemError.Format, "RXN-V30-MEND",
            "missing M  END in RXN V3000")
        else ()
      val rList = List.rev (!rListRev)
      val pList = List.rev (!pListRev)
      val aList = List.rev (!aListRev)
      val () =
        case !expectedCounts of
          NONE => ()
        | SOME (er, ep, ea) =>
            if List.length rList <> er orelse List.length pList <> ep
               orelse List.length aList <> ea
            then ChemError.fail (ChemError.Format, "RXN-V30-CNT",
              "RXN V3000 COUNTS mismatch")
            else ()
    in
      fromParts {
        reactants = rList,
        agents = aList,
        products = pList,
        props = [],
        title = titleStr
      }
    end

  fun parseRxnLines (lim : ChemLimits.limits, lines : string list) : reaction =
    case lines of
      hdr :: titleLn :: _ :: _ :: rest =>
        let val hTrim = trim hdr
        in
          if hTrim = "$RXN V3000" then
            parseRxnV3000Lines (lim, trim titleLn, rest)
          else if hTrim = "$RXN" then
            (case rest of
               countsLn :: molLines =>
                 parseRxnV2000Lines (lim, trim titleLn, countsLn, molLines)
             | [] =>
                 ChemError.fail (ChemError.Format, "RXN-COUNTS",
                   "missing counts line in RXN V2000"))
          else
            ChemError.fail (ChemError.Format, "RXN-HEADER",
              "expected '$RXN' or '$RXN V3000' header")
        end
    | _ =>
        ChemError.fail (ChemError.Format, "RXN-HEADER",
          "MDL RXN record requires at least 4 header lines")

  fun parseRxnWith (lim : ChemLimits.limits) (s : string) : reaction =
    (checkInputLimit (lim, s, "RXN-INPUT-BYTES");
     parseRxnLines (lim, splitLines s))

  fun parseRxn (s : string) : reaction =
    parseRxnWith ChemLimits.defaults s

  (* ---- MDL RDfile ---- *)

  fun parseRdfileWith (lim : ChemLimits.limits) (s : string) : reaction list =
    let
      val () = checkInputLimit (lim, s, "RDF-INPUT-BYTES")
      val lines = splitLines s
    in
      case lines of
        [] => ChemError.fail (ChemError.Format, "RDF-HEADER", "empty RDfile")
      | hdr :: rest0 =>
          if not (String.isPrefix "$RDFILE" (trim hdr)) then
            ChemError.fail (ChemError.Format, "RDF-HEADER", "expected '$RDFILE' header")
          else
            let
              val rest1 =
                case rest0 of
                  ln :: more =>
                    if String.isPrefix "$DATM" (trim ln) then more else rest0
                | [] => []

              fun isRecordStart (t : string) : bool =
                String.isPrefix "$RFMT" t
                orelse String.isPrefix "$MFMT" t
                orelse t = "$RXN"
                orelse t = "$RXN V3000"

              fun splitDataAndRest ([], curKeyOpt, curValLines, propsRev) =
                    let
                      val propsRev' =
                        case curKeyOpt of
                          NONE => propsRev
                        | SOME k => (k, String.concatWith "\n" (List.rev curValLines)) :: propsRev
                    in
                      (List.rev propsRev', [])
                    end
                | splitDataAndRest (ln :: lns, curKeyOpt, curValLines, propsRev) =
                    let val t = trim ln
                    in
                      if isRecordStart t then
                        let
                          val propsRev' =
                            case curKeyOpt of
                              NONE => propsRev
                            | SOME k => (k, String.concatWith "\n" (List.rev curValLines)) :: propsRev
                        in
                          (List.rev propsRev', ln :: lns)
                        end
                      else if String.isPrefix "$DTYPE" t then
                        let
                          val propsRev' =
                            case curKeyOpt of
                              NONE => propsRev
                            | SOME k => (k, String.concatWith "\n" (List.rev curValLines)) :: propsRev
                          val kStr = trim (String.substring (t, 6, String.size t - 6))
                        in
                          splitDataAndRest (lns, SOME kStr, [], propsRev')
                        end
                      else if String.isPrefix "$DATUM" t then
                        let val vStr = trim (String.substring (t, 6, String.size t - 6))
                        in splitDataAndRest (lns, curKeyOpt, [vStr], propsRev)
                        end
                      else
                        case curKeyOpt of
                          NONE => splitDataAndRest (lns, NONE, [], propsRev)
                        | SOME _ => splitDataAndRest (lns, curKeyOpt, ln :: curValLines, propsRev)
                    end

              fun takeUntilDataOrRec ([], acc) = (List.rev acc, [])
                | takeUntilDataOrRec (ln :: lns, acc) =
                    let val t = trim ln
                    in
                      if String.isPrefix "$DTYPE" t
                         orelse String.isPrefix "$RFMT" t
                         orelse String.isPrefix "$MFMT" t
                         orelse (not (List.null acc)
                                 andalso (t = "$RXN" orelse t = "$RXN V3000"))
                      then (List.rev acc, ln :: lns)
                      else takeUntilDataOrRec (lns, ln :: acc)
                    end

              fun parseRecords ([], acc) = List.rev acc
                | parseRecords (ln :: lns, acc) =
                    let val t = trim ln
                    in
                      if t = "" then parseRecords (lns, acc)
                      else if String.isPrefix "$RFMT" t then
                        let
                          val afterRfmt =
                            case lns of
                              l2 :: more2 =>
                                if String.isPrefix "$RIREG" (trim l2)
                                   orelse String.isPrefix "$REREG" (trim l2)
                                then more2
                                else lns
                            | [] => []
                          val (rxnBodyLines, afterBody) = takeUntilDataOrRec (afterRfmt, [])
                          val baseRxn = parseRxnLines (lim, rxnBodyLines)
                          val (recProps, nextRecLines) = splitDataAndRest (afterBody, NONE, [], [])
                          val fullRxn = fromParts {
                            reactants = #reactantMols baseRxn,
                            agents = #agentMols baseRxn,
                            products = #productMols baseRxn,
                            props = #propsList baseRxn @ recProps,
                            title = #titleStr baseRxn
                          }
                        in
                          parseRecords (nextRecLines, fullRxn :: acc)
                        end
                      else if t = "$RXN" orelse t = "$RXN V3000" then
                        let
                          val (rxnBodyLines, afterBody) = takeUntilDataOrRec (ln :: lns, [])
                          val baseRxn = parseRxnLines (lim, rxnBodyLines)
                          val (recProps, nextRecLines) = splitDataAndRest (afterBody, NONE, [], [])
                          val fullRxn = fromParts {
                            reactants = #reactantMols baseRxn,
                            agents = #agentMols baseRxn,
                            products = #productMols baseRxn,
                            props = #propsList baseRxn @ recProps,
                            title = #titleStr baseRxn
                          }
                        in
                          parseRecords (nextRecLines, fullRxn :: acc)
                        end
                      else if String.isPrefix "$MFMT" t then
                        let
                          val (molLines, afterBody) = takeUntilDataOrRec (lns, [])
                          val mol = ChemMolFile.parseMolWith lim (String.concatWith "\n" molLines ^ "\n")
                          val (recProps, nextRecLines) = splitDataAndRest (afterBody, NONE, [], [])
                          val molRxn = fromParts {
                            reactants = [mol],
                            agents = [],
                            products = [],
                            props = recProps,
                            title = ChemMol.title mol
                          }
                        in
                          parseRecords (nextRecLines, molRxn :: acc)
                        end
                      else
                        ChemError.fail (ChemError.Format, "RDF-RECORD",
                          "unexpected line in RDfile: " ^ ln)
                    end
            in
              parseRecords (rest1, [])
            end
    end

  fun parseRdfile (s : string) : reaction list =
    parseRdfileWith ChemLimits.defaults s

  fun toRdfile (rxns : reaction list) : string =
    let
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, "$RDFILE 1\n")
      val () = CharBuf.pushString (buf, "$DATM    2026-12-21\n")
      fun needsV3000 (rxn : reaction) : bool =
        List.exists (fn m =>
          ChemMol.atomCount m > 999 orelse ChemMol.bondCount m > 999)
          (#reactantMols rxn @ #agentMols rxn @ #productMols rxn)
      fun emitOne (idx, rxn) =
        let
          val rxnBlock =
            if needsV3000 rxn then toRxnV3000 rxn else toRxnV2000 rxn
        in
          CharBuf.pushString (buf, "$RFMT $RIREG " ^ Int.toString idx ^ "\n");
          CharBuf.pushString (buf, rxnBlock);
          List.app (fn (k, v) =>
            if k = "cxsmiles" then ()
            else
              (CharBuf.pushString (buf, "$DTYPE " ^ k ^ "\n");
               CharBuf.pushString (buf, "$DATUM " ^ v ^ "\n")))
            (#propsList rxn)
        end
      fun loop (_, []) = ()
        | loop (i, r :: rs) = (emitOne (i, r); loop (i + 1, rs))
    in
      loop (1, rxns);
      CharBuf.toString buf
    end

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
    in
      if maxProducts = 0 then []
      else
        let
          val targets = List.map (fn m => ensureTargetSanitized (limits, m)) inputMols
          val kekTargets = Vector.fromList (List.map kekulizeQuiet targets)
          val sanTargets = Vector.fromList targets
          val rTmplVec = Vector.fromList rTemplates
          val pTmplVec = Vector.fromList pTemplates

          (* Validate reactant atom-map uniqueness and match each template *)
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
              val allReactantMaps =
                Vector.foldl (fn (rT, s) =>
                  Vector.foldl (fn (ta, acc) =>
                    case #atomMap ta of
                      NONE => acc
                    | SOME am => IntSet.add (acc, am)) s (#atoms rT)) IntSet.empty rTmplVec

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

                      (* 3a. Add bonds from product template pT *)
                      val () =
                        Vector.app (fn pb =>
                          let
                            val uNew = Array.sub (prodQToNew, #src pb)
                            val vNew = Array.sub (prodQToNew, #dst pb)
                            val (ord, arom) =
                              if #order pb <> ChemMol.BondAny then (#order pb, #aromatic pb)
                              else
                                case (DynArray.sub (newToOrigin, uNew),
                                      DynArray.sub (newToOrigin, vNew)) of
                                  ({fromTarget = SOME (r1, t1), ...},
                                   {fromTarget = SOME (r2, t2), ...}) =>
                                    if r1 = r2 then
                                      (case ChemMol.bondBetween (Vector.sub (kekTargets, r1), t1, t2) of
                                         SOME rb =>
                                           let val bd = ChemMol.bond (Vector.sub (kekTargets, r1), rb)
                                           in (#order bd, #aromatic bd)
                                           end
                                       | NONE => (ChemMol.Single, false))
                                    else (ChemMol.Single, false)
                                | _ => (ChemMol.Single, false)
                          in
                            addUniqueBond (uNew, vNew, ord, arom, #dir pb,
                              ChemMol.BondStereoNone, NONE)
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
                          fun resolveStereo newA =
                            if newA >= nNew then ()
                            else
                              let
                                val {fromTarget, fromProdQ} = DynArray.sub (newToOrigin, newA)
                                val newNbrs = List.map #1 (ChemMol.neighbors (molPre, newA))
                                val newAt = ChemMol.atom (molPre, newA)
                                val newLigs =
                                  if List.length newNbrs = 3 then newNbrs @ [~1]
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
                                              then mappedPLigs0 @ [~1]
                                              else mappedPLigs0
                                          in
                                            if List.length mappedPLigs = 4 andalso List.length newLigs = 4 then
                                              if parityIsOdd (mappedPLigs, newLigs) then flipTetra pSt
                                              else pSt
                                            else
                                              (* Partial product template with unmatched substituent *)
                                              if oldSt = ChemMol.TetraCW orelse oldSt = ChemMol.TetraCCW then
                                                (case transferOld (rIdx, t, oldSt, NONE) of
                                                   NONE => pSt
                                                 | SOME retSt =>
                                                     let
                                                       val rT = Vector.sub (rTmplVec, rIdx)
                                                       val rStOpt =
                                                         case IntMap.find (Array.sub (targetMatchInfo, rIdx), t) of
                                                           SOME (qr, _) =>
                                                             let val rst = #stereo (Vector.sub (#atoms rT, qr))
                                                             in if rst = ChemMol.TetraCW orelse rst = ChemMol.TetraCCW
                                                                then SOME rst else NONE
                                                             end
                                                         | NONE => NONE
                                                     in
                                                       case rStOpt of
                                                         SOME rSt => if rSt <> pSt then flipTetra retSt else retSt
                                                       | NONE => retSt
                                                     end)
                                              else pSt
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
                                              then mappedPLigs0 @ [~1]
                                              else mappedPLigs0
                                          in
                                            if List.length mappedPLigs = 4 andalso List.length newLigs = 4 then
                                              if parityIsOdd (mappedPLigs, newLigs) then flipTetra pSt
                                              else pSt
                                            else pSt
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
      val mat : Rational.t array array =
        Array.tabulate (nRows, fn r =>
          Array.tabulate (nCols, fn c =>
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
                in Rational.fromInt (sign * q)
                end
            end))

      (* Exact Gauss-Jordan RREF over Rational.t *)
      val pivotRow = ref 0
      val pivotsRev = ref ([] : (int * int) list)
      val isPivotCol = Array.array (nCols, false)

      fun rrefCol col =
        if col >= nCols orelse !pivotRow >= nRows then ()
        else
          let
            val pr = !pivotRow
            fun findNonZero r =
              if r >= nRows then ~1
              else if not (Rational.isZero (Array.sub (Array.sub (mat, r), col))) then r
              else findNonZero (r + 1)
            val nzRow = findNonZero pr
          in
            if nzRow < 0 then rrefCol (col + 1)
            else
              (if nzRow <> pr then
                 let val tmp = Array.sub (mat, pr)
                 in
                   Array.update (mat, pr, Array.sub (mat, nzRow));
                   Array.update (mat, nzRow, tmp)
                 end
               else ();
               let
                 val pRowArr = Array.sub (mat, pr)
                 val pivInv = Rational.inv (Array.sub (pRowArr, col))
                 fun scaleC c =
                   if c >= nCols then ()
                   else (Array.update (pRowArr, c, Rational.* (Array.sub (pRowArr, c), pivInv));
                         scaleC (c + 1))
                 val () = scaleC col
                 fun elimRow r =
                   if r >= nRows then ()
                   else if r = pr then elimRow (r + 1)
                   else
                     let
                       val rArr = Array.sub (mat, r)
                       val fac = Array.sub (rArr, col)
                     in
                       if not (Rational.isZero fac) then
                         let
                           fun subC c =
                             if c >= nCols then ()
                             else
                               (Array.update (rArr, c,
                                  Rational.- (Array.sub (rArr, c),
                                    Rational.* (fac, Array.sub (pRowArr, c))));
                                subC (c + 1))
                         in
                           subC col
                         end
                       else ();
                       elimRow (r + 1)
                     end
               in
                 elimRow 0;
                 Array.update (isPivotCol, col, true);
                 pivotsRev := (pr, col) :: !pivotsRev;
                 pivotRow := pr + 1;
                 rrefCol (col + 1)
               end)
          end

      val () = rrefCol 0
      val rank = !pivotRow
      val nullity = nCols - rank
      val () =
        if nullity = 0 then
          ChemError.fail (ChemError.Reaction, "BAL-IMPOSSIBLE",
            "no non-trivial stoichiometric solution exists")
        else if nullity <> 1 then
          ChemError.fail (ChemError.Reaction, "BAL-UNDERDETERMINED",
            "stoichiometric system is underdetermined with nullity " ^ Int.toString nullity)
        else ()

      val freeCol =
        let
          fun findFree c =
            if c >= nCols then
              ChemError.fail (ChemError.Reaction, "BAL-INTERNAL", "no free column found")
            else if not (Array.sub (isPivotCol, c)) then c
            else findFree (c + 1)
        in
          findFree 0
        end

      val sol = Array.array (nCols, Rational.zero)
      val () = Array.update (sol, freeCol, Rational.one)
      val () = List.app (fn (pr, pc) =>
        Array.update (sol, pc, Rational.~ (Array.sub (Array.sub (mat, pr), freeCol))))
        (!pivotsRev)

      (* Check if all entries have the same strict sign (all > 0 or all < 0) *)
      val allPos =
        let
          fun chk c =
            c >= nCols orelse (Rational.sign (Array.sub (sol, c)) > 0 andalso chk (c + 1))
        in chk 0
        end
      val allNeg =
        let
          fun chk c =
            c >= nCols orelse (Rational.sign (Array.sub (sol, c)) < 0 andalso chk (c + 1))
        in chk 0
        end
      val () =
        if not allPos andalso not allNeg then
          ChemError.fail (ChemError.Reaction, "BAL-IMPOSSIBLE",
            "equation has no strictly positive stoichiometric solution")
        else ()
      val () =
        if allNeg then
          let
            fun negC c =
              if c >= nCols then ()
              else (Array.update (sol, c, Rational.~ (Array.sub (sol, c))); negC (c + 1))
          in
            negC 0
          end
        else ()

      (* Clear denominators via IntInf LCM and divide by GCD *)
      val commonLcm =
        let
          fun foldL (c, acc) =
            if c >= nCols then acc
            else foldL (c + 1, Rational.lcm (acc, Rational.den (Array.sub (sol, c))))
        in
          foldL (0, IntInf.fromInt 1)
        end
      val intSol =
        Array.tabulate (nCols, fn c =>
          let val r = Array.sub (sol, c)
          in IntInf.* (Rational.num r, IntInf.div (commonLcm, Rational.den r))
          end)
      val commonGcd =
        let
          fun foldG (c, acc) =
            if c >= nCols then acc
            else foldG (c + 1, Rational.gcd (acc, Array.sub (intSol, c)))
        in
          foldG (1, Array.sub (intSol, 0))
        end
      val reducedSol =
        List.tabulate (nCols, fn c => IntInf.div (Array.sub (intSol, c), commonGcd))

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
            if z <> 1 then addZ (1, #explicitH at + #implicitH at) else ();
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
