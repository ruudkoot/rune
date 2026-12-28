(* Macromolecular structural biology hierarchy, bounded streaming PDB and
   PDBx/mmCIF I/O, CHARMM/NAMD DCD trajectories, and structural analyses.

   Implements: CHEM_BIO *)
structure ChemBio :> CHEM_BIO =
struct
  datatype sec_struct =
      Coil
    | HelixAlpha
    | Helix310
    | HelixPi
    | StrandBeta
    | Turn
    | Bend

  type bio_atom = {
    serial : int,
    name : string,
    altLoc : string,
    atomicNum : int,
    element : string,
    pos : Geom3d.point3,
    occupancy : real,
    bFactor : real,
    charge : string,
    isHet : bool
  }

  type residue = {
    name : string,
    seqId : int,
    iCode : string,
    isHet : bool,
    secStruct : sec_struct,
    atoms : bio_atom vector
  }

  type chain = {
    id : string,
    residues : residue vector
  }

  type model = {
    id : int,
    chains : chain vector
  }

  type structure_bio = {
    id : string,
    title : string,
    models : model vector,
    spaceGroup : string option,
    unitCell : {a : real, b : real, c : real, alpha : real, beta : real, gamma : real} option,
    conect : (int * int) list
  }

  type dcd_trajectory = {
    nAtoms : int,
    frames : Geom3d.point3 vector vector,
    unitCells : (real * real * real * real * real * real) option vector,
    deltaT : real
  }

  (* ---- String, Numeric, and Formatting Helpers ---- *)

  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun stripTrailingCr (s : string) : string =
    let val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\r" then
        String.substring (s, 0, n - 1)
      else s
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

  fun toUpperAscii (s : string) : string =
    String.map Char.toUpper s

  fun normalizeElemCase (s : string) : string =
    let val t = trim s
    in
      if t = "" then ""
      else
        let
          val cs = String.explode t
          val head = Char.toUpper (hd cs)
          val rest = List.map Char.toLower (tl cs)
        in
          String.implode (head :: rest)
        end
    end

  fun parseIntStrict (s : string, ctx : string) : int =
    let
      val t = trim s
      val n = String.size t
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun allDigs i =
        if i >= n then true
        else isDig (String.sub (t, i)) andalso allDigs (i + 1)
    in
      if n = 0 then
        ChemError.fail (ChemError.Format, "BIO-INT", "empty integer in " ^ ctx)
      else
        let
          val c0 = String.sub (t, 0)
          val (isNeg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
        in
          if start >= n orelse not (allDigs start) then
            ChemError.fail (ChemError.Format, "BIO-INT",
              "invalid integer '" ^ t ^ "' in " ^ ctx)
          else
            let
              val digits = if start = 0 then t else String.substring (t, start, n - start)
              val clean = if isNeg then "~" ^ digits else digits
            in
              (case Int.fromString clean of
                 SOME v => v
               | NONE =>
                   ChemError.fail (ChemError.Format, "BIO-INT",
                     "invalid integer '" ^ t ^ "' in " ^ ctx))
              handle Overflow =>
                ChemError.fail (ChemError.Format, "BIO-INT-OVERFLOW",
                  "integer overflow '" ^ t ^ "' in " ^ ctx)
            end
        end
    end

  fun parseRealStrict (s : string, ctx : string) : real =
    let
      val t = trim s
      val n = String.size t
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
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
        ChemError.fail (ChemError.Format, "BIO-REAL", "invalid real '" ^ t ^ "' in " ^ ctx)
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
             SOME x =>
               if Real.isFinite x then x
               else ChemError.fail (ChemError.Format, "BIO-REAL-NONFINITE",
                 "non-finite real '" ^ t ^ "' in " ^ ctx)
           | NONE =>
               ChemError.fail (ChemError.Format, "BIO-REAL",
                 "invalid real '" ^ t ^ "' in " ^ ctx))
          handle Overflow =>
            ChemError.fail (ChemError.Format, "BIO-REAL-OVERFLOW",
              "real overflow '" ^ t ^ "' in " ^ ctx)
        end
    end

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in
      if n >= w then s
      else String.implode (List.tabulate (w - n, fn _ => #" ")) ^ s
    end

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in
      if n >= w then s
      else s ^ String.implode (List.tabulate (w - n, fn _ => #" "))
    end

  fun smlStrToAscii (s : string) : string =
    String.map (fn c => if c = #"~" then #"-" else c) s

  fun fmtIntWidth (w : int, n : int) : string =
    let
      val s = smlStrToAscii (Int.toString n)
      val len = String.size s
    in
      if len > w then String.substring (s, len - w, w)
      else padLeft (w, s)
    end

  fun fmtRealWidth (w : int, prec : int, x : real) : string =
    let
      val y =
        if not (Real.isFinite x) then 0.0
        else if Real.abs x < 0.5 * Math.pow (10.0, Real.fromInt (~prec)) then 0.0
        else x
      val s = smlStrToAscii (Real.fmt (StringCvt.FIX (SOME prec)) y)
      val len = String.size s
    in
      if len > w then String.substring (s, 0, w)
      else padLeft (w, s)
    end

  fun fmtRealPlain (prec : int, x : real) : string =
    let
      val y =
        if not (Real.isFinite x) then 0.0
        else if Real.abs x < 0.5 * Math.pow (10.0, Real.fromInt (~prec)) then 0.0
        else x
    in
      smlStrToAscii (Real.fmt (StringCvt.FIX (SOME prec)) y)
    end

  fun resolveElement (elemRaw : string, atomName : string, isHet : bool) : int * string =
    let
      val eNorm = normalizeElemCase elemRaw
    in
      if eNorm <> "" then
        case ChemElement.bySymbol eNorm of
          SOME el => (#atomicNum el, #symbol el)
        | NONE => (0, eNorm)
      else
        let
          val nm = trim atomName
          val letters =
            String.implode
              (List.filter Char.isAlpha (String.explode nm))
        in
          if letters = "" then (0, "")
          else if not isHet then
            let val c1 = String.str (Char.toUpper (String.sub (letters, 0)))
            in
              case ChemElement.bySymbol c1 of
                SOME el => (#atomicNum el, #symbol el)
              | NONE => (0, c1)
            end
          else
            let
              val twoOpt =
                if String.size letters >= 2 then
                  ChemElement.bySymbol (normalizeElemCase (String.substring (letters, 0, 2)))
                else NONE
            in
              case twoOpt of
                SOME el => (#atomicNum el, #symbol el)
              | NONE =>
                  let val c1 = String.str (Char.toUpper (String.sub (letters, 0)))
                  in
                    case ChemElement.bySymbol c1 of
                      SOME el => (#atomicNum el, #symbol el)
                    | NONE => (0, c1)
                  end
            end
        end
    end

  (* ---- Hierarchy Construction Helpers ---- *)

  type ss_range = {
    chain1 : string,
    seq1 : int,
    iCode1 : string,
    chain2 : string,
    seq2 : int,
    iCode2 : string,
    ss : sec_struct
  }

  fun resInRange (chainId : string, r : residue, sr : ss_range) : bool =
    if chainId <> #chain1 sr orelse #chain1 sr <> #chain2 sr then false
    else
      let
        val cmp1 =
          case Int.compare (#seqId r, #seq1 sr) of
            EQUAL => String.compare (#iCode r, #iCode1 sr)
          | ord => ord
        val cmp2 =
          case Int.compare (#seqId r, #seq2 sr) of
            EQUAL => String.compare (#iCode r, #iCode2 sr)
          | ord => ord
      in
        cmp1 <> LESS andalso cmp2 <> GREATER
      end

  fun applySsRanges (ranges : ss_range list, models : model vector) : model vector =
    if List.null ranges then models
    else
      Vector.map (fn mdl =>
        {
          id = #id mdl,
          chains = Vector.map (fn ch =>
            let val cid = #id ch
            in
              {
                id = cid,
                residues = Vector.map (fn res =>
                  if #isHet res then res
                  else
                    case List.find (fn sr => resInRange (cid, res, sr)) ranges of
                      SOME sr => {
                        name = #name res,
                        seqId = #seqId res,
                        iCode = #iCode res,
                        isHet = #isHet res,
                        secStruct = #ss sr,
                        atoms = #atoms res
                      }
                    | NONE => res) (#residues ch)
              }
            end) (#chains mdl)
        }) models

  type res_acc = {
    name : string,
    seqId : int,
    iCode : string,
    isHet : bool,
    secStruct : sec_struct,
    atoms : bio_atom DynArray.t
  }

  type chain_acc = {
    id : string,
    residues : res_acc DynArray.t,
    resIndex : int StringMap.map ref
  }

  type model_acc = {
    id : int,
    chains : chain_acc DynArray.t,
    chainIndex : int StringMap.map ref
  }

  fun newModelAcc (id : int) : model_acc = {
    id = id,
    chains = DynArray.new (4, {
      id = "",
      residues = DynArray.new (0, {
        name = "", seqId = 0, iCode = "", isHet = false, secStruct = Coil,
        atoms = DynArray.new (0, {
          serial = 0, name = "", altLoc = "", atomicNum = 0, element = "",
          pos = Geom3d.origin3, occupancy = 1.0, bFactor = 0.0, charge = "", isHet = false
        })
      }),
      resIndex = ref StringMap.empty
    }),
    chainIndex = ref StringMap.empty
  }

  val dummyAtom : bio_atom = {
    serial = 0, name = "", altLoc = "", atomicNum = 0, element = "",
    pos = Geom3d.origin3, occupancy = 1.0, bFactor = 0.0, charge = "", isHet = false
  }

  val dummyResAcc : res_acc = {
    name = "", seqId = 0, iCode = "", isHet = false, secStruct = Coil,
    atoms = DynArray.new (0, dummyAtom)
  }

  val dummyChainAcc : chain_acc = {
    id = "",
    residues = DynArray.new (0, dummyResAcc),
    resIndex = ref StringMap.empty
  }

  fun addAtomToModel (mdl : model_acc, chainId : string, resName : string,
                      seqId : int, iCode : string, isHet : bool,
                      at : bio_atom) : unit =
    let
      val chAcc =
        case StringMap.find (!(#chainIndex mdl), chainId) of
          SOME idx => DynArray.sub (#chains mdl, idx)
        | NONE =>
            let
              val idx = DynArray.length (#chains mdl)
              val ca : chain_acc = {
                id = chainId,
                residues = DynArray.new (16, dummyResAcc),
                resIndex = ref StringMap.empty
              }
            in
              DynArray.push (#chains mdl, ca);
              #chainIndex mdl := StringMap.insert (!(#chainIndex mdl), chainId, idx);
              ca
            end
      val rKey =
        Int.toString seqId ^ "\000" ^ iCode ^ "\000" ^ resName ^ "\000"
        ^ (if isHet then "1" else "0")
      val rAcc =
        case StringMap.find (!(#resIndex chAcc), rKey) of
          SOME rIdx => DynArray.sub (#residues chAcc, rIdx)
        | NONE =>
            let
              val rIdx = DynArray.length (#residues chAcc)
              val ra : res_acc = {
                name = resName,
                seqId = seqId,
                iCode = iCode,
                isHet = isHet,
                secStruct = Coil,
                atoms = DynArray.new (8, dummyAtom)
              }
            in
              DynArray.push (#residues chAcc, ra);
              #resIndex chAcc := StringMap.insert (!(#resIndex chAcc), rKey, rIdx);
              ra
            end
    in
      DynArray.push (#atoms rAcc, at)
    end

  fun freezeModel (mdl : model_acc) : model = {
    id = #id mdl,
    chains = Vector.tabulate (DynArray.length (#chains mdl), fn ci =>
      let val ch = DynArray.sub (#chains mdl, ci)
      in
        {
          id = #id ch,
          residues = Vector.tabulate (DynArray.length (#residues ch), fn ri =>
            let val r = DynArray.sub (#residues ch, ri)
            in
              {
                name = #name r,
                seqId = #seqId r,
                iCode = #iCode r,
                isHet = #isHet r,
                secStruct = #secStruct r,
                atoms = DynArray.toVector (#atoms r)
              }
            end)
        }
      end)
  }

  (* ---- Bounded Streaming Legacy PDB Parser ---- *)

  fun dedupConect (pairs : (int * int) list) : (int * int) list =
    let
      val sorted =
        ListSort.sort (fn ((a1, b1), (a2, b2)) =>
          case Int.compare (a1, a2) of
            EQUAL => Int.compare (b1, b2)
          | ord => ord) pairs
      fun uniq ([], acc) = List.rev acc
        | uniq ([x], acc) = List.rev (x :: acc)
        | uniq (x :: (y :: rest), acc) =
            if x = y then uniq (y :: rest, acc)
            else uniq (y :: rest, x :: acc)
    in
      uniq (sorted, [])
    end

  fun newPdbLineConsumer (lim : ChemLimits.limits) =
    let
      val idRef = ref ""
      val titlePartsRev = ref ([] : string list)
      val sgRef = ref (NONE : string option)
      val cellRef = ref (NONE : {a : real, b : real, c : real, alpha : real, beta : real, gamma : real} option)
      val conectRev = ref ([] : (int * int) list)
      val conectCount = ref 0
      val pendingLinksRev = ref ([] : ((string * int * string * string) * (string * int * string * string)) list)
      val pendingLinkCount = ref 0
      val ssRangesRev = ref ([] : ss_range list)
      val modelsRev = ref ([] : model list)
      val modelCount = ref 0
      val curModelOpt : model_acc option ref = ref NONE
      val explicitModel = ref false
      val totalAtoms = ref 0
      val stopParsing = ref false

      fun flushModel () =
        case !curModelOpt of
          SOME m =>
            (if DynArray.length (#chains m) > 0 orelse !explicitModel then
               (if !modelCount >= #maxConformers lim then
                  ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-MODELS",
                    "PDB model count exceeds maxConformers")
                else
                  (modelCount := !modelCount + 1;
                   modelsRev := freezeModel m :: !modelsRev))
             else ();
             curModelOpt := NONE;
             explicitModel := false)
        | NONE => ()

      fun ensureModel () : model_acc =
        case !curModelOpt of
          SOME m => m
        | NONE =>
            let val m = newModelAcc 1
            in curModelOpt := SOME m; m
            end

      fun consumeLine (ln : string) : unit =
        if !stopParsing then ()
        else
          let
            val recTag = sliceSafe (ln, 0, 6)
          in
            if recTag = "HEADER" then
              let val code = sliceTrim (ln, 62, 66)
              in if code <> "" then idRef := code else ()
              end
            else if recTag = "TITLE " then
              let val part = sliceTrim (ln, 10, 80)
              in if part <> "" then titlePartsRev := part :: !titlePartsRev else ()
              end
            else if recTag = "CRYST1" then
              let
                val aS = sliceTrim (ln, 6, 15)
                val bS = sliceTrim (ln, 15, 24)
                val cS = sliceTrim (ln, 24, 33)
                val alS = sliceTrim (ln, 33, 40)
                val beS = sliceTrim (ln, 40, 47)
                val gaS = sliceTrim (ln, 47, 54)
                val sgS = sliceTrim (ln, 55, 66)
              in
                if aS <> "" andalso bS <> "" andalso cS <> "" then
                  let
                    val a = parseRealStrict (aS, "PDB CRYST1 a")
                    val b = parseRealStrict (bS, "PDB CRYST1 b")
                    val c = parseRealStrict (cS, "PDB CRYST1 c")
                    val al = if alS <> "" then parseRealStrict (alS, "PDB CRYST1 alpha") else 90.0
                    val be = if beS <> "" then parseRealStrict (beS, "PDB CRYST1 beta") else 90.0
                    val ga = if gaS <> "" then parseRealStrict (gaS, "PDB CRYST1 gamma") else 90.0
                    val () =
                      if a <= 0.0 orelse b <= 0.0 orelse c <= 0.0
                         orelse al <= 0.0 orelse al >= 180.0
                         orelse be <= 0.0 orelse be >= 180.0
                         orelse ga <= 0.0 orelse ga >= 180.0 then
                        ChemError.fail (ChemError.Symmetry, "PDB-CRYST1",
                          "invalid PDB CRYST1 unit cell parameters")
                      else ()
                  in
                    cellRef := SOME {a = a, b = b, c = c, alpha = al, beta = be, gamma = ga};
                    if sgS <> "" then sgRef := SOME sgS else ()
                  end
                else ()
              end
            else if recTag = "MODEL " orelse trim ln = "MODEL" then
              let
                val () = flushModel ()
                val () =
                  if !modelCount >= #maxConformers lim then
                    ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-MODELS",
                      "PDB model count exceeds maxConformers")
                  else ()
                val mStr = sliceTrim (ln, 10, 14)
                val mId = if mStr = "" then !modelCount + 1
                          else parseIntStrict (mStr, "PDB MODEL id")
              in
                curModelOpt := SOME (newModelAcc mId);
                explicitModel := true
              end
            else if recTag = "ENDMDL" then
              flushModel ()
            else if recTag = "ATOM  " orelse recTag = "HETATM" then
              let
                val nextCount = !totalAtoms + 1
                val () =
                  if nextCount > #maxAtoms lim then
                    ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-ATOMS",
                      "PDB atom count exceeds maxAtoms")
                  else totalAtoms := nextCount
                val isHet = (recTag = "HETATM")
                val serStr = sliceTrim (ln, 6, 11)
                val serial = if serStr = "" then nextCount
                             else parseIntStrict (serStr, "PDB atom serial")
                val atomName = sliceTrim (ln, 12, 16)
                val altLoc = sliceTrim (ln, 16, 17)
                val resName = sliceTrim (ln, 17, 20)
                val chainId = sliceTrim (ln, 21, 22)
                val seqStr = sliceTrim (ln, 22, 26)
                val seqId = if seqStr = "" then 1 else parseIntStrict (seqStr, "PDB resSeq")
                val iCode = sliceTrim (ln, 26, 27)
                val x = parseRealStrict (sliceTrim (ln, 30, 38), "PDB atom X")
                val y = parseRealStrict (sliceTrim (ln, 38, 46), "PDB atom Y")
                val z = parseRealStrict (sliceTrim (ln, 46, 54), "PDB atom Z")
                val occStr = sliceTrim (ln, 54, 60)
                val occ = if occStr = "" then 1.0 else parseRealStrict (occStr, "PDB occupancy")
                val bfStr = sliceTrim (ln, 60, 66)
                val bFac = if bfStr = "" then 0.0 else parseRealStrict (bfStr, "PDB B-factor")
                val elemRaw = sliceTrim (ln, 76, 78)
                val charge = sliceTrim (ln, 78, 80)
                val (zNum, elemSym) = resolveElement (elemRaw, atomName, isHet)
                val mdl = ensureModel ()
              in
                addAtomToModel (mdl, chainId, resName, seqId, iCode, isHet, {
                  serial = serial,
                  name = atomName,
                  altLoc = altLoc,
                  atomicNum = zNum,
                  element = elemSym,
                  pos = Geom3d.pt3 (x, y, z),
                  occupancy = occ,
                  bFactor = bFac,
                  charge = charge,
                  isHet = isHet
                })
              end
            else if recTag = "HELIX " then
              let
                val c1 = sliceTrim (ln, 19, 20)
                val s1Str = sliceTrim (ln, 21, 25)
                val i1 = sliceTrim (ln, 25, 26)
                val c2 = sliceTrim (ln, 31, 32)
                val s2Str = sliceTrim (ln, 33, 37)
                val i2 = sliceTrim (ln, 37, 38)
                val clsStr = sliceTrim (ln, 38, 40)
              in
                if s1Str <> "" andalso s2Str <> "" then
                  let
                    val s1 = parseIntStrict (s1Str, "PDB HELIX initSeqNum")
                    val s2 = parseIntStrict (s2Str, "PDB HELIX endSeqNum")
                    val cls = if clsStr = "" then 1 else parseIntStrict (clsStr, "PDB HELIX class")
                    val ss =
                      case cls of
                        3 => HelixPi
                      | 5 => Helix310
                      | _ => HelixAlpha
                  in
                    ssRangesRev := {
                      chain1 = c1, seq1 = s1, iCode1 = i1,
                      chain2 = c2, seq2 = s2, iCode2 = i2, ss = ss
                    } :: !ssRangesRev
                  end
                else ()
              end
            else if recTag = "SHEET " then
              let
                val c1 = sliceTrim (ln, 21, 22)
                val s1Str = sliceTrim (ln, 22, 26)
                val i1 = sliceTrim (ln, 26, 27)
                val c2 = sliceTrim (ln, 32, 33)
                val s2Str = sliceTrim (ln, 33, 37)
                val i2 = sliceTrim (ln, 37, 38)
              in
                if s1Str <> "" andalso s2Str <> "" then
                  let
                    val s1 = parseIntStrict (s1Str, "PDB SHEET initSeqNum")
                    val s2 = parseIntStrict (s2Str, "PDB SHEET endSeqNum")
                  in
                    ssRangesRev := {
                      chain1 = c1, seq1 = s1, iCode1 = i1,
                      chain2 = c2, seq2 = s2, iCode2 = i2, ss = StrandBeta
                    } :: !ssRangesRev
                  end
                else ()
              end
            else if recTag = "SSBOND" then
              let
                val c1 = sliceTrim (ln, 15, 16)
                val s1Str = sliceTrim (ln, 17, 21)
                val i1 = sliceTrim (ln, 21, 22)
                val c2 = sliceTrim (ln, 29, 30)
                val s2Str = sliceTrim (ln, 31, 35)
                val i2 = sliceTrim (ln, 35, 36)
                val sym1 = sliceTrim (ln, 59, 65)
                val sym2 = sliceTrim (ln, 66, 72)
              in
                if s1Str <> "" andalso s2Str <> "" andalso sym1 = sym2 then
                  let
                    val s1 = parseIntStrict (s1Str, "PDB SSBOND seqNum1")
                    val s2 = parseIntStrict (s2Str, "PDB SSBOND seqNum2")
                    val nextL = !pendingLinkCount + 1
                  in
                    if nextL > #maxBonds lim then
                      ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-CONECT",
                        "PDB SSBOND/LINK count exceeds maxBonds")
                    else
                      (pendingLinkCount := nextL;
                       pendingLinksRev := ((c1, s1, i1, "SG"), (c2, s2, i2, "SG")) :: !pendingLinksRev)
                  end
                else ()
              end
            else if recTag = "LINK  " then
              let
                val a1 = sliceTrim (ln, 12, 16)
                val c1 = sliceTrim (ln, 21, 22)
                val s1Str = sliceTrim (ln, 22, 26)
                val i1 = sliceTrim (ln, 26, 27)
                val a2 = sliceTrim (ln, 42, 46)
                val c2 = sliceTrim (ln, 51, 52)
                val s2Str = sliceTrim (ln, 52, 56)
                val i2 = sliceTrim (ln, 56, 57)
                val sym1 = sliceTrim (ln, 59, 65)
                val sym2 = sliceTrim (ln, 66, 72)
              in
                if a1 <> "" andalso s1Str <> "" andalso a2 <> "" andalso s2Str <> ""
                   andalso sym1 = sym2 then
                  let
                    val s1 = parseIntStrict (s1Str, "PDB LINK resSeq1")
                    val s2 = parseIntStrict (s2Str, "PDB LINK resSeq2")
                    val nextL = !pendingLinkCount + 1
                  in
                    if nextL > #maxBonds lim then
                      ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-CONECT",
                        "PDB SSBOND/LINK count exceeds maxBonds")
                    else
                      (pendingLinkCount := nextL;
                       pendingLinksRev := ((c1, s1, i1, a1), (c2, s2, i2, a2)) :: !pendingLinksRev)
                  end
                else ()
              end
            else if recTag = "CONECT" then
              let
                val srcStr = sliceTrim (ln, 6, 11)
                fun addPair (lo, hi) =
                  let val tgtStr = sliceTrim (ln, lo, hi)
                  in
                    if tgtStr <> "" then
                      let
                        val a = parseIntStrict (srcStr, "PDB CONECT src")
                        val b = parseIntStrict (tgtStr, "PDB CONECT dst")
                      in
                        if a > 0 andalso b > 0 andalso a <> b then
                          let val nextC = !conectCount + 1
                          in
                            if nextC > #maxBonds lim then
                              ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-CONECT",
                                "PDB CONECT count exceeds maxBonds")
                            else
                              (conectCount := nextC;
                               conectRev := (Int.min (a, b), Int.max (a, b)) :: !conectRev)
                          end
                        else ()
                      end
                    else ()
                  end
              in
                if srcStr <> "" then
                  (addPair (11, 16);
                   addPair (16, 21);
                   addPair (21, 26);
                   addPair (26, 31))
                else ()
              end
            else if recTag = "END   " orelse trim ln = "END" then
              (flushModel (); stopParsing := true)
            else ()
          end

      fun finish () : structure_bio =
        let
          val () = flushModel ()
          val rawModels = Vector.fromList (List.rev (!modelsRev))
          val finalModels = applySsRanges (List.rev (!ssRangesRev), rawModels)
          val () =
            if not (List.null (!pendingLinksRev)) andalso Vector.length finalModels > 0 then
              let
                val m0 = Vector.sub (finalModels, 0)
                val lookup : int StringMap.map ref = ref StringMap.empty
                val () =
                  Vector.app (fn ch =>
                    Vector.app (fn res =>
                      Vector.app (fn at =>
                        let
                          val key = #id ch ^ "\000" ^ Int.toString (#seqId res) ^ "\000"
                                    ^ #iCode res ^ "\000" ^ trim (#name at)
                        in
                          if not (StringMap.member (!lookup, key))
                             orelse #altLoc at = "" orelse #altLoc at = "A" then
                            lookup := StringMap.insert (!lookup, key, #serial at)
                          else ()
                        end) (#atoms res)) (#residues ch)) (#chains m0)
                fun mkKey (c, s, ic, a) = c ^ "\000" ^ Int.toString s ^ "\000" ^ ic ^ "\000" ^ a
              in
                List.app (fn (p1, p2) =>
                  case (StringMap.find (!lookup, mkKey p1), StringMap.find (!lookup, mkKey p2)) of
                    (SOME s1, SOME s2) =>
                      if s1 <> s2 then
                        let val nextC = !conectCount + 1
                        in
                          if nextC > #maxBonds lim then
                            ChemError.fail (ChemError.LimitExceeded, "PDB-MAX-CONECT",
                              "PDB CONECT/LINK/SSBOND count exceeds maxBonds")
                          else
                            (conectCount := nextC;
                             conectRev := (Int.min (s1, s2), Int.max (s1, s2)) :: !conectRev)
                        end
                      else ()
                  | _ => ()) (List.rev (!pendingLinksRev))
              end
            else ()
        in
          {
            id = !idRef,
            title = String.concatWith " " (List.rev (!titlePartsRev)),
            models = finalModels,
            spaceGroup = !sgRef,
            unitCell = !cellRef,
            conect = dedupConect (!conectRev)
          }
        end
    in
      (consumeLine, finish, stopParsing)
    end

  datatype stream_codec =
      CodecPlain
    | CodecGzip of Gzip.inflater
    | CodecBzip2 of Bzip2.inflater
    | CodecXz of Xz.inflater
    | CodecZstd of Zstd.inflater

  fun mapCompressError (ex : exn) : 'a =
    case ex of
      Deflate.CompressError {code, message, ...} =>
        if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "LZMA-DICT-LIMIT" then
          ChemError.fail (ChemError.LimitExceeded, code, message)
        else
          ChemError.fail (ChemError.Format, code, message)
    | PullBuf.StreamLimitExceeded {limit} =>
        ChemError.fail (ChemError.LimitExceeded, "PDB-STREAM-LIMIT",
          "PDB stream exceeds limit " ^ IntInf.toString limit)
    | IO.Io {name, function, ...} =>
        ChemError.fail (ChemError.Format, "PDB-IO",
          "I/O error in " ^ function ^ " for " ^ name)
    | _ => raise ex

  fun detectStreamCodec (lim : ChemLimits.limits, pathOpt : string option,
                         head : Word8Vector.vector) : stream_codec =
    let
      val maxDecompPos = IntInf.max (IntInf.fromInt 0, #maxDecompressedBytes lim)
      val maxOut = SOME maxDecompPos
      val maxWin = IntInf.min (maxDecompPos, Zstd.defaultMaxWindowBytes)
      val maxDictOpt =
        case #maxDictSize Xz.defaultDecodeOptions of
          NONE =>
            let val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
            in SOME (IntInf.toInt (IntInf.min (maxDecompPos, maxI)))
            end
        | SOME d => SOME (IntInf.toInt (IntInf.min (maxDecompPos, IntInf.fromInt d)))
      fun mkXz () =
        CodecXz (Xz.newInflater {
          maxOutput = maxOut,
          maxDictSize = maxDictOpt,
          verifyCheck = true,
          concatenated = true
        })
      fun mkZstd () =
        CodecZstd (Zstd.newInflater {
          maxOutput = maxOut,
          maxWindowBytes = SOME maxWin,
          multiFrame = true
        })
      val n = Word8Vector.length head
      fun hasSuffix suf =
        case pathOpt of
          SOME p => String.isSuffix suf (String.map Char.toLower p)
        | NONE => false
    in
      if n = 0 then CodecPlain
      else if Gzip.isGzip head then CodecGzip (Gzip.newInflater {maxOutput = maxOut})
      else if Bzip2.isBzip2 head then CodecBzip2 (Bzip2.newInflater {maxOutput = maxOut, multiStream = true})
      else if Xz.isXz head then mkXz ()
      else if Zstd.isZstd head then mkZstd ()
      else if hasSuffix ".gz" then CodecGzip (Gzip.newInflater {maxOutput = maxOut})
      else if hasSuffix ".bz2" then CodecBzip2 (Bzip2.newInflater {maxOutput = maxOut, multiStream = true})
      else if hasSuffix ".xz" then mkXz ()
      else if hasSuffix ".zst" then mkZstd ()
      else CodecPlain
    end

  fun parsePdbSourceInternal (lim : ChemLimits.limits, pathOpt : string option,
                              src : ByteSource.source) : structure_bio =
    let
      val () = ChemLimits.validate lim
      val head = ByteSource.readAt (src, IntInf.fromInt 0, 6)
        handle ex => mapCompressError ex
      val codec = detectStreamCodec (lim, pathOpt, head)
      val srcPos = ref (IntInf.fromInt 0)
      val rawEof = ref false
      val isCompressed =
        case codec of
          CodecPlain => false
        | _ => true

      fun readRawChunk () : Word8Vector.vector =
        let
          val v = ByteSource.readAt (src, !srcPos, 16384)
            handle ex => mapCompressError ex
          val got = Word8Vector.length v
          val nextPos = IntInf.+ (!srcPos, IntInf.fromInt got)
        in
          if IntInf.> (nextPos, #maxInputBytes lim) then
            ChemError.fail (ChemError.LimitExceeded, "PDB-INPUT-BYTES",
              "PDB input stream exceeds maxInputBytes")
          else (srcPos := nextPos; v)
        end

      fun nextChunk () : Word8VectorSlice.slice option =
        if !rawEof then NONE
        else
          case codec of
            CodecPlain =>
              let val v = readRawChunk ()
              in
                if Word8Vector.length v = 0 then (rawEof := true; NONE)
                else SOME (Word8VectorSlice.full v)
              end
          | CodecGzip inf =>
              let
                fun pull () =
                  let val v = readRawChunk ()
                  in
                    if Word8Vector.length v = 0 then
                      (rawEof := true;
                       (Gzip.finishInflate inf handle ex => mapCompressError ex);
                       NONE)
                    else
                      let
                        val {out, ...} =
                          Gzip.inflateChunk (inf, Word8VectorSlice.full v)
                          handle ex => mapCompressError ex
                      in
                        if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                        else pull ()
                      end
                  end
              in
                pull ()
              end
          | CodecBzip2 inf =>
              let
                fun pull () =
                  let val v = readRawChunk ()
                  in
                    if Word8Vector.length v = 0 then
                      (rawEof := true;
                       (Bzip2.finishInflate inf handle ex => mapCompressError ex);
                       NONE)
                    else
                      let
                        val {out, ...} =
                          Bzip2.inflateChunk (inf, Word8VectorSlice.full v)
                          handle ex => mapCompressError ex
                      in
                        if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                        else pull ()
                      end
                  end
              in
                pull ()
              end
          | CodecXz inf =>
              let
                fun pull () =
                  let val v = readRawChunk ()
                  in
                    if Word8Vector.length v = 0 then
                      (rawEof := true;
                       (Xz.finishInflate inf handle ex => mapCompressError ex);
                       NONE)
                    else
                      let
                        val {out, ...} =
                          Xz.inflateChunk (inf, Word8VectorSlice.full v)
                          handle ex => mapCompressError ex
                      in
                        if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                        else pull ()
                      end
                  end
              in
                pull ()
              end
          | CodecZstd inf =>
              let
                fun pull () =
                  let val v = readRawChunk ()
                  in
                    if Word8Vector.length v = 0 then
                      (rawEof := true;
                       (Zstd.finishInflate inf handle ex => mapCompressError ex);
                       NONE)
                    else
                      let
                        val {out, ...} =
                          Zstd.inflateChunk (inf, Word8VectorSlice.full v)
                          handle ex => mapCompressError ex
                      in
                        if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                        else pull ()
                      end
                  end
              in
                pull ()
              end

      val pb = PullBuf.fromChunks {
        nextChunk = nextChunk,
        maxBytes = SOME (if isCompressed then #maxDecompressedBytes lim else #maxInputBytes lim)
      }
      val chunkRef = ref (Word8Vector.fromList [])
      val chunkPosRef = ref 0
      val lineBuf = ByteBuf.new 128
      val firstLineRef = ref true
      val skipNextLfRef = ref false
      val eofRef = ref false
      val maxLineBytes =
        if isCompressed then #maxDecompressedBytes lim else #maxInputBytes lim

      fun readLine () : string option =
        if !eofRef then NONE
        else
          let
            val () = ByteBuf.clear lineBuf
            val seenAny = ref false

            fun finishLine (raw : string) : string =
              if !firstLineRef then (firstLineRef := false; stripUtf8Bom raw)
              else raw

            fun refill () : bool =
              let
                val v = PullBuf.takeUpTo (pb, 8192)
                  handle ex => mapCompressError ex
              in
                if Word8Vector.length v = 0 then (eofRef := true; false)
                else (chunkRef := v; chunkPosRef := 0; true)
              end

            fun scan () : string option =
              let
                val v = !chunkRef
                val n = Word8Vector.length v
                val pos = !chunkPosRef
              in
                if pos >= n then
                  if refill () then scan ()
                  else if not (!seenAny) andalso ByteBuf.length lineBuf = 0 then NONE
                  else SOME (finishLine (stripTrailingCr (ByteBuf.toString lineBuf)))
                else if !skipNextLfRef then
                  (skipNextLfRef := false;
                   if Word8Vector.sub (v, pos) = 0wx0A then
                     (chunkPosRef := pos + 1; scan ())
                   else scan ())
                else
                  let
                    val () = seenAny := true
                    fun findEol i =
                      if i >= n then ~1
                      else
                        let val b = Word8Vector.sub (v, i)
                        in if b = 0wx0A orelse b = 0wx0D then i else findEol (i + 1)
                        end
                    val eolIdx = findEol pos
                  in
                    if eolIdx >= 0 then
                      let
                        val take = eolIdx - pos
                        val b = Word8Vector.sub (v, eolIdx)
                        val () =
                          if IntInf.> (IntInf.fromInt (ByteBuf.length lineBuf + take), maxLineBytes) then
                            ChemError.fail (ChemError.LimitExceeded, "PDB-LINE-BYTES",
                              "PDB line exceeds byte limit")
                          else ()
                      in
                        if take > 0 then
                          ByteBuf.pushSlice (lineBuf, Word8VectorSlice.slice (v, pos, SOME take))
                        else ();
                        if b = 0wx0D then
                          if eolIdx + 1 < n andalso Word8Vector.sub (v, eolIdx + 1) = 0wx0A then
                            chunkPosRef := eolIdx + 2
                          else if eolIdx + 1 >= n then
                            (chunkPosRef := n; skipNextLfRef := true)
                          else
                            chunkPosRef := eolIdx + 1
                        else
                          chunkPosRef := eolIdx + 1;
                        SOME (finishLine (ByteBuf.toString lineBuf))
                      end
                    else
                      let
                        val take = n - pos
                        val () =
                          if IntInf.> (IntInf.fromInt (ByteBuf.length lineBuf + take), maxLineBytes) then
                            ChemError.fail (ChemError.LimitExceeded, "PDB-LINE-BYTES",
                              "PDB line exceeds byte limit")
                          else ()
                      in
                        ByteBuf.pushSlice (lineBuf, Word8VectorSlice.slice (v, pos, SOME take));
                        chunkPosRef := n;
                        scan ()
                      end
                  end
              end
          in
            scan ()
          end

      val (consumeLine, finish, stopParsing) = newPdbLineConsumer lim
      fun loop () =
        if !stopParsing then ()
        else
          case readLine () of
            NONE => ()
          | SOME ln => (consumeLine ln; loop ())
      val () = loop ()
    in
      finish ()
    end

  fun parsePdbStream (lim : ChemLimits.limits) (src : ByteSource.source) : structure_bio =
    parsePdbSourceInternal (lim, NONE, src)

  fun parsePdbFile (lim : ChemLimits.limits) (path : string) : structure_bio =
    let
      val src = ByteSource.fromFile path
        handle ex => mapCompressError ex
    in
      let val res = parsePdbSourceInternal (lim, SOME path, src)
      in (ByteSource.close src handle _ => (); res)
      end
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun parsePdbWith (lim : ChemLimits.limits) (s0 : string) : structure_bio =
    let
      val () = ChemLimits.validate lim
      val () =
        if IntInf.> (IntInf.fromInt (String.size s0), #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "PDB-INPUT-BYTES",
            "PDB input exceeds maxInputBytes")
        else ()
      val s = stripUtf8Bom s0
      val n = String.size s
      val (consumeLine, finish, stopParsing) = newPdbLineConsumer lim
      fun scanLines i =
        if !stopParsing orelse i >= n then ()
        else
          let
            fun findEol j =
              if j >= n then (n, n)
              else
                let val c = String.sub (s, j)
                in
                  if c = #"\n" then (j, j + 1)
                  else if c = #"\r" then
                    if j + 1 < n andalso String.sub (s, j + 1) = #"\n" then (j, j + 2)
                    else (j, j + 1)
                  else findEol (j + 1)
                end
            val (lineEnd, nextI) = findEol i
            val ln = String.substring (s, i, lineEnd - i)
          in
            consumeLine ln;
            scanLines nextI
          end
      val () = scanLines 0
    in
      finish ()
    end

  fun parsePdb (s : string) : structure_bio =
    parsePdbWith ChemLimits.defaults s

  (* ---- Legacy PDB Formatter ---- *)

  fun formatPdbAtomName (name : string, elem : string) : string =
    let
      val nm = trim name
      val el = toUpperAscii (trim elem)
      val n = String.size nm
    in
      if n >= 4 then String.substring (nm, 0, 4)
      else if n = 0 then "    "
      else if String.size el = 2 andalso String.isPrefix el (toUpperAscii nm) then
        padRight (4, nm)
      else if n <= 3 then
        " " ^ padRight (3, nm)
      else nm
    end

  fun formatPdbChar1 (s : string) : string =
    if s = "" then " " else String.str (String.sub (s, 0))

  fun formatPdbResName (s : string) : string =
    let val t = trim s
    in
      if String.size t > 3 then String.substring (t, 0, 3)
      else padLeft (3, t)
    end

  fun toPdb (st : structure_bio) : string =
    let
      val buf = CharBuf.new 1024
      val idCode =
        let val t = trim (#id st)
        in
          if String.size t >= 4 then String.substring (t, 0, 4)
          else if t <> "" then padRight (4, t)
          else ""
        end
      val () =
        if idCode <> "" then
          CharBuf.pushString (buf,
            padRight (62, "HEADER") ^ idCode ^ "\n")
        else ()

      val () =
        let
          val t = trim (#title st)
          fun emitTitle (pos, lineNum) =
            if pos >= String.size t then ()
            else
              let
                val rem = String.size t - pos
                val take = Int.min (70, rem)
                val chunk = String.substring (t, pos, take)
                val hdr =
                  if lineNum = 1 then "TITLE     "
                  else "TITLE   " ^ fmtIntWidth (2, lineNum) ^ " "
              in
                CharBuf.pushString (buf, hdr ^ chunk ^ "\n");
                emitTitle (pos + take, lineNum + 1)
              end
        in
          if t <> "" then emitTitle (0, 1) else ()
        end

      val () =
        case #unitCell st of
          NONE => ()
        | SOME {a, b, c, alpha, beta, gamma} =>
            let
              val sg = Option.getOpt (#spaceGroup st, "P 1")
              val sgPad =
                if String.size sg > 11 then String.substring (sg, 0, 11)
                else padRight (11, sg)
            in
              CharBuf.pushString (buf,
                "CRYST1"
                ^ fmtRealWidth (9, 3, a)
                ^ fmtRealWidth (9, 3, b)
                ^ fmtRealWidth (9, 3, c)
                ^ fmtRealWidth (7, 2, alpha)
                ^ fmtRealWidth (7, 2, beta)
                ^ fmtRealWidth (7, 2, gamma)
                ^ " " ^ sgPad
                ^ "   1\n")
            end

      val models = #models st
      val nModels = Vector.length models
      val multiModel = nModels > 1

      fun emitModel (mdl : model) : unit =
        let
          val () =
            if multiModel then
              CharBuf.pushString (buf, "MODEL     " ^ fmtIntWidth (4, #id mdl) ^ "\n")
            else ()
          val nextSerial = ref 1
          fun emitChain (ch : chain) : unit =
            let
              val cid = formatPdbChar1 (#id ch)
              val resVec = #residues ch
              val nRes = Vector.length resVec
              val lastPolyRes : residue option ref = ref NONE
              val emittedTer = ref false

              fun emitTerIfNeeded () =
                if not (!emittedTer) then
                  case !lastPolyRes of
                    NONE => ()
                  | SOME r =>
                      (emittedTer := true;
                       CharBuf.pushString (buf,
                         "TER   "
                         ^ fmtIntWidth (5, !nextSerial mod 100000)
                         ^ "      "
                         ^ formatPdbResName (#name r)
                         ^ " " ^ cid
                         ^ fmtIntWidth (4, #seqId r)
                         ^ formatPdbChar1 (#iCode r) ^ "\n");
                       nextSerial := !nextSerial + 1)
                else ()

              fun loopRes ri =
                if ri >= nRes then emitTerIfNeeded ()
                else
                  let
                    val r = Vector.sub (resVec, ri)
                    val () =
                      if #isHet r then emitTerIfNeeded ()
                      else lastPolyRes := SOME r
                    val recName = if #isHet r then "HETATM" else "ATOM  "
                    val rName = formatPdbResName (#name r)
                    val sId = fmtIntWidth (4, #seqId r)
                    val iC = formatPdbChar1 (#iCode r)
                    val atoms = #atoms r
                    val nAtoms = Vector.length atoms
                    fun loopAt ai =
                      if ai >= nAtoms then ()
                      else
                        let
                          val at = Vector.sub (atoms, ai)
                          val ser = if #serial at > 0 then #serial at else !nextSerial
                          val () = nextSerial := Int.max (!nextSerial + 1, ser + 1)
                          val elemStr = padLeft (2, toUpperAscii (trim (#element at)))
                          val elem2 =
                            if String.size elemStr > 2 then String.substring (elemStr, 0, 2)
                            else elemStr
                          val chgNorm =
                            let
                              val ct = trim (#charge at)
                              val cn = String.size ct
                            in
                              if cn = 0 then ""
                              else if cn = 2 andalso (String.sub (ct, 0) = #"+" orelse String.sub (ct, 0) = #"-")
                                      andalso Char.isDigit (String.sub (ct, 1)) then
                                String.str (String.sub (ct, 1)) ^ String.str (String.sub (ct, 0))
                              else if cn = 1 andalso Char.isDigit (String.sub (ct, 0)) andalso ct <> "0" then
                                ct ^ "+"
                              else ct
                            end
                          val chgStr = padLeft (2, chgNorm)
                          val chg2 =
                            if String.size chgStr > 2 then String.substring (chgStr, 0, 2)
                            else chgStr
                        in
                          CharBuf.pushString (buf,
                            recName
                            ^ fmtIntWidth (5, ser mod 100000)
                            ^ " "
                            ^ formatPdbAtomName (#name at, #element at)
                            ^ formatPdbChar1 (#altLoc at)
                            ^ rName
                            ^ " "
                            ^ cid
                            ^ sId
                            ^ iC
                            ^ "   "
                            ^ fmtRealWidth (8, 3, #x (#pos at))
                            ^ fmtRealWidth (8, 3, #y (#pos at))
                            ^ fmtRealWidth (8, 3, #z (#pos at))
                            ^ fmtRealWidth (6, 2, #occupancy at)
                            ^ fmtRealWidth (6, 2, #bFactor at)
                            ^ "          "
                            ^ elem2
                            ^ chg2 ^ "\n");
                          loopAt (ai + 1)
                        end
                  in
                    loopAt 0;
                    loopRes (ri + 1)
                  end
            in
              loopRes 0
            end
        in
          Vector.app emitChain (#chains mdl);
          if multiModel then CharBuf.pushString (buf, "ENDMDL\n") else ()
        end

      val () = Vector.app emitModel models

      val () =
        let
          val conMap : int list IntMap.map ref = ref IntMap.empty
          fun insertDir (a, b) =
            let val prev = Option.getOpt (IntMap.find (!conMap, a), [])
            in conMap := IntMap.insert (!conMap, a, b :: prev)
            end
          val () = List.app (fn (a, b) => (insertDir (a, b); insertDir (b, a))) (#conect st)
          fun emitGroup (src, []) = ()
            | emitGroup (src, targets) =
                let
                  fun take4 (0, xs, acc) = (List.rev acc, xs)
                    | take4 (_, [], acc) = (List.rev acc, [])
                    | take4 (k, x :: xs, acc) = take4 (k - 1, xs, x :: acc)
                  val (chunk, rest) = take4 (4, targets, [])
                in
                  CharBuf.pushString (buf, "CONECT" ^ fmtIntWidth (5, src));
                  List.app (fn t => CharBuf.pushString (buf, fmtIntWidth (5, t))) chunk;
                  CharBuf.pushChar (buf, #"\n");
                  emitGroup (src, rest)
                end
        in
          IntMap.appi (fn (src, tgts) =>
            let
              val sorted = ListSort.sort Int.compare tgts
              fun uniq ([], acc) = List.rev acc
                | uniq ([x], acc) = List.rev (x :: acc)
                | uniq (x :: (y :: rest), acc) =
                    if x = y then uniq (y :: rest, acc)
                    else uniq (y :: rest, x :: acc)
            in
              emitGroup (src, uniq (sorted, []))
            end) (!conMap)
        end

      val () = CharBuf.pushString (buf, "END\n")
    in
      CharBuf.toString buf
    end

  (* ---- PDBx / mmCIF I/O over ChemCif ---- *)

  fun cifCellStr (row : ChemCif.value vector, colOpt : int option) : string =
    case colOpt of
      NONE => ""
    | SOME idx =>
        if idx < 0 orelse idx >= Vector.length row then ""
        else
          case ChemCif.valueToString (Vector.sub (row, idx)) of
            SOME s => trim s
          | NONE => ""

  fun cifCellInt (row : ChemCif.value vector, colOpt : int option, def : int) : int =
    case colOpt of
      NONE => def
    | SOME idx =>
        if idx < 0 orelse idx >= Vector.length row then def
        else
          case ChemCif.valueToInt (Vector.sub (row, idx)) of
            SOME n => n
          | NONE => def

  fun cifCellReal (row : ChemCif.value vector, colOpt : int option, ctx : string) : real =
    case colOpt of
      NONE => ChemError.fail (ChemError.Format, "MMCIF-COL", "missing column " ^ ctx)
    | SOME idx =>
        if idx < 0 orelse idx >= Vector.length row then
          ChemError.fail (ChemError.Format, "MMCIF-COL", "missing cell " ^ ctx)
        else
          case ChemCif.valueToReal (Vector.sub (row, idx)) of
            SOME x => x
          | NONE => ChemError.fail (ChemError.Format, "MMCIF-REAL", "invalid real in " ^ ctx)

  fun cifCellRealOpt (row : ChemCif.value vector, colOpt : int option, def : real) : real =
    case colOpt of
      NONE => def
    | SOME idx =>
        if idx < 0 orelse idx >= Vector.length row then def
        else
          case ChemCif.valueToReal (Vector.sub (row, idx)) of
            SOME x => x
          | NONE => def

  fun firstCol (tbl : ChemCif.loop_table, names : string list) : int option =
    case names of
      [] => NONE
    | nm :: rest =>
        case ChemCif.loopColumnIndex (tbl, nm) of
          SOME i => SOME i
        | NONE => firstCol (tbl, rest)

  fun allCols (tbl : ChemCif.loop_table, names : string list) : int list =
    List.mapPartial (fn nm => ChemCif.loopColumnIndex (tbl, nm)) names

  fun cifRowStr (row : ChemCif.value vector, cols : int list) : string =
    case cols of
      [] => ""
    | idx :: rest =>
        if idx < 0 orelse idx >= Vector.length row then cifRowStr (row, rest)
        else
          case ChemCif.valueToString (Vector.sub (row, idx)) of
            SOME s =>
              let val t = trim s
              in if t <> "" then t else cifRowStr (row, rest)
              end
          | NONE => cifRowStr (row, rest)

  fun cifRowInt (row : ChemCif.value vector, cols : int list, def : int) : int =
    case cols of
      [] => def
    | idx :: rest =>
        if idx < 0 orelse idx >= Vector.length row then cifRowInt (row, rest, def)
        else
          case ChemCif.valueToInt (Vector.sub (row, idx)) of
            SOME n => n
          | NONE => cifRowInt (row, rest, def)

  fun parseMmcifWith (lim : ChemLimits.limits) (s : string) : structure_bio =
    let
      val doc = ChemCif.parseWith lim s
      val blk =
        case #blocks doc of
          b :: _ => b
        | [] => ChemError.fail (ChemError.Format, "MMCIF-NO-BLOCK",
            "mmCIF document has no data_ block")
      val entryId =
        case ChemCif.getString (blk, "_entry.id") of
          SOME v => trim v
        | NONE => #name blk
      val title = Option.getOpt (Option.map trim (ChemCif.getString (blk, "_struct.title")), "")
      val sg =
        case ChemCif.getString (blk, "_symmetry.space_group_name_H-M") of
          SOME v => SOME (trim v)
        | NONE => Option.map trim (ChemCif.getString (blk, "_space_group.name_H-M_alt"))
      val unitCell =
        case (ChemCif.getReal (blk, "_cell.length_a"),
              ChemCif.getReal (blk, "_cell.length_b"),
              ChemCif.getReal (blk, "_cell.length_c"),
              ChemCif.getReal (blk, "_cell.angle_alpha"),
              ChemCif.getReal (blk, "_cell.angle_beta"),
              ChemCif.getReal (blk, "_cell.angle_gamma")) of
          (SOME a, SOME b, SOME c, SOME al, SOME be, SOME ga) =>
            SOME {a = a, b = b, c = c, alpha = al, beta = be, gamma = ga}
        | _ => NONE

      val ssRangesRev = ref ([] : ss_range list)
      val () =
        case ChemCif.findLoop (blk, "_struct_conf.") of
          NONE => ()
        | SOME tbl =>
            let
              val cType = firstCol (tbl, ["_struct_conf.conf_type_id"])
              val cC1 = allCols (tbl, ["_struct_conf.beg_auth_asym_id", "_struct_conf.beg_label_asym_id"])
              val cS1 = allCols (tbl, ["_struct_conf.beg_auth_seq_id", "_struct_conf.beg_label_seq_id"])
              val cI1 = firstCol (tbl, ["_struct_conf.pdbx_beg_PDB_ins_code"])
              val cC2 = allCols (tbl, ["_struct_conf.end_auth_asym_id", "_struct_conf.end_label_asym_id"])
              val cS2 = allCols (tbl, ["_struct_conf.end_auth_seq_id", "_struct_conf.end_label_seq_id"])
              val cI2 = firstCol (tbl, ["_struct_conf.pdbx_end_PDB_ins_code"])
            in
              List.app (fn rowList =>
                let
                  val rv = Vector.fromList rowList
                  val tp = toUpperAscii (cifCellStr (rv, cType))
                  val ssOpt =
                    if String.isPrefix "HELX_RH_3T" tp orelse String.isSubstring "310" tp then SOME Helix310
                    else if String.isPrefix "HELX_RH_PI" tp orelse String.isSubstring "_PI" tp then SOME HelixPi
                    else if String.isPrefix "HELX" tp then SOME HelixAlpha
                    else if String.isPrefix "TURN" tp then SOME Turn
                    else NONE
                in
                  case ssOpt of
                    NONE => ()
                  | SOME ss =>
                      let
                        val s1 = cifRowInt (rv, cS1, 0)
                        val s2 = cifRowInt (rv, cS2, ~1)
                      in
                        if s1 <= s2 then
                          ssRangesRev := {
                            chain1 = cifRowStr (rv, cC1),
                            seq1 = s1,
                            iCode1 = cifCellStr (rv, cI1),
                            chain2 = cifRowStr (rv, cC2),
                            seq2 = s2,
                            iCode2 = cifCellStr (rv, cI2),
                            ss = ss
                          } :: !ssRangesRev
                        else ()
                      end
                end) (#rows tbl)
            end

      val () =
        case ChemCif.findLoop (blk, "_struct_sheet_range.") of
          NONE => ()
        | SOME tbl =>
            let
              val cC1 = allCols (tbl, ["_struct_sheet_range.beg_auth_asym_id", "_struct_sheet_range.beg_label_asym_id"])
              val cS1 = allCols (tbl, ["_struct_sheet_range.beg_auth_seq_id", "_struct_sheet_range.beg_label_seq_id"])
              val cI1 = firstCol (tbl, ["_struct_sheet_range.pdbx_beg_PDB_ins_code"])
              val cC2 = allCols (tbl, ["_struct_sheet_range.end_auth_asym_id", "_struct_sheet_range.end_label_asym_id"])
              val cS2 = allCols (tbl, ["_struct_sheet_range.end_auth_seq_id", "_struct_sheet_range.end_label_seq_id"])
              val cI2 = firstCol (tbl, ["_struct_sheet_range.pdbx_end_PDB_ins_code"])
            in
              List.app (fn rowList =>
                let
                  val rv = Vector.fromList rowList
                  val s1 = cifRowInt (rv, cS1, 0)
                  val s2 = cifRowInt (rv, cS2, ~1)
                in
                  if s1 <= s2 then
                    ssRangesRev := {
                      chain1 = cifRowStr (rv, cC1),
                      seq1 = s1,
                      iCode1 = cifCellStr (rv, cI1),
                      chain2 = cifRowStr (rv, cC2),
                      seq2 = s2,
                      iCode2 = cifCellStr (rv, cI2),
                      ss = StrandBeta
                    } :: !ssRangesRev
                  else ()
                end) (#rows tbl)
            end

      val atomLookup : int StringMap.map ref = ref StringMap.empty
      val modelIndex : int IntMap.map ref = ref IntMap.empty
      val modelArr : model_acc DynArray.t = DynArray.new (4, newModelAcc 1)
      val firstModelIdOpt : int option ref = ref NONE

      val () =
        case ChemCif.findLoop (blk, "_atom_site.") of
          NONE => ()
        | SOME tbl =>
            let
              val nRows = List.length (#rows tbl)
              val () =
                if nRows > #maxAtoms lim then
                  ChemError.fail (ChemError.LimitExceeded, "MMCIF-MAX-ATOMS",
                    "mmCIF _atom_site row count exceeds maxAtoms")
                else ()
              val cGrp = firstCol (tbl, ["_atom_site.group_PDB"])
              val cId = firstCol (tbl, ["_atom_site.id"])
              val cSym = firstCol (tbl, ["_atom_site.type_symbol"])
              val cAtom = allCols (tbl, ["_atom_site.label_atom_id", "_atom_site.auth_atom_id"])
              val cAlt = firstCol (tbl, ["_atom_site.label_alt_id"])
              val cComp = allCols (tbl, ["_atom_site.auth_comp_id", "_atom_site.label_comp_id"])
              val cAsym = allCols (tbl, ["_atom_site.auth_asym_id", "_atom_site.label_asym_id"])
              val cSeq = allCols (tbl, ["_atom_site.auth_seq_id", "_atom_site.label_seq_id"])
              val cIns = firstCol (tbl, ["_atom_site.pdbx_PDB_ins_code"])
              val cX = firstCol (tbl, ["_atom_site.Cartn_x"])
              val cY = firstCol (tbl, ["_atom_site.Cartn_y"])
              val cZ = firstCol (tbl, ["_atom_site.Cartn_z"])
              val cOcc = firstCol (tbl, ["_atom_site.occupancy"])
              val cBf = firstCol (tbl, ["_atom_site.B_iso_or_equiv"])
              val cChg = firstCol (tbl, ["_atom_site.pdbx_formal_charge"])
              val cMod = firstCol (tbl, ["_atom_site.pdbx_PDB_model_num"])

              fun processRows (_, []) = ()
                | processRows (idx, rowList :: rest) =
                    let
                      val rv = Vector.fromList rowList
                      val grp = cifCellStr (rv, cGrp)
                      val isHet = (toUpperAscii grp = "HETATM")
                      val serial = cifCellInt (rv, cId, idx + 1)
                      val atomName = cifRowStr (rv, cAtom)
                      val altLoc = cifCellStr (rv, cAlt)
                      val resName = cifRowStr (rv, cComp)
                      val chainId = cifRowStr (rv, cAsym)
                      val seqId = cifRowInt (rv, cSeq, 1)
                      val iCode = cifCellStr (rv, cIns)
                      val x = cifCellReal (rv, cX, "_atom_site.Cartn_x")
                      val y = cifCellReal (rv, cY, "_atom_site.Cartn_y")
                      val z = cifCellReal (rv, cZ, "_atom_site.Cartn_z")
                      val occ = cifCellRealOpt (rv, cOcc, 1.0)
                      val bFac = cifCellRealOpt (rv, cBf, 0.0)
                      val chg = cifCellStr (rv, cChg)
                      val elemRaw = cifCellStr (rv, cSym)
                      val (zNum, elemSym) = resolveElement (elemRaw, atomName, isHet)
                      val mId = cifCellInt (rv, cMod, 1)
                      val () =
                        case !firstModelIdOpt of
                          NONE => firstModelIdOpt := SOME mId
                        | SOME _ => ()
                      val mAcc =
                        case IntMap.find (!modelIndex, mId) of
                          SOME mi => DynArray.sub (modelArr, mi)
                        | NONE =>
                            let
                              val mi = DynArray.length modelArr
                              val () =
                                if mi >= #maxConformers lim then
                                  ChemError.fail (ChemError.LimitExceeded, "MMCIF-MAX-MODELS",
                                    "mmCIF model count exceeds maxConformers")
                                else ()
                              val ma = newModelAcc mId
                            in
                              DynArray.push (modelArr, ma);
                              modelIndex := IntMap.insert (!modelIndex, mId, mi);
                              ma
                            end
                      val lkKey = chainId ^ "\000" ^ Int.toString seqId ^ "\000" ^ iCode ^ "\000" ^ atomName
                    in
                      if !firstModelIdOpt = SOME mId
                         andalso (not (StringMap.member (!atomLookup, lkKey))
                                  orelse altLoc = "" orelse altLoc = "A") then
                        atomLookup := StringMap.insert (!atomLookup, lkKey, serial)
                      else ();
                      addAtomToModel (mAcc, chainId, resName, seqId, iCode, isHet, {
                        serial = serial,
                        name = atomName,
                        altLoc = altLoc,
                        atomicNum = zNum,
                        element = elemSym,
                        pos = Geom3d.pt3 (x, y, z),
                        occupancy = occ,
                        bFactor = bFac,
                        charge = chg,
                        isHet = isHet
                      });
                      processRows (idx + 1, rest)
                    end
            in
              processRows (0, #rows tbl)
            end

      val conectRev = ref ([] : (int * int) list)
      val conectCnt = ref 0
      val () =
        case ChemCif.findLoop (blk, "_struct_conn.") of
          NONE => ()
        | SOME tbl =>
            let
              val cType = firstCol (tbl, ["_struct_conn.conn_type_id"])
              val cC1 = allCols (tbl, ["_struct_conn.ptnr1_auth_asym_id", "_struct_conn.ptnr1_label_asym_id"])
              val cS1 = allCols (tbl, ["_struct_conn.ptnr1_auth_seq_id", "_struct_conn.ptnr1_label_seq_id"])
              val cI1 = firstCol (tbl, ["_struct_conn.pdbx_ptnr1_PDB_ins_code", "_struct_conn.ptnr1_pdbx_PDB_ins_code"])
              val cA1 = allCols (tbl, ["_struct_conn.ptnr1_label_atom_id", "_struct_conn.ptnr1_auth_atom_id"])
              val cC2 = allCols (tbl, ["_struct_conn.ptnr2_auth_asym_id", "_struct_conn.ptnr2_label_asym_id"])
              val cS2 = allCols (tbl, ["_struct_conn.ptnr2_auth_seq_id", "_struct_conn.ptnr2_label_seq_id"])
              val cI2 = firstCol (tbl, ["_struct_conn.pdbx_ptnr2_PDB_ins_code", "_struct_conn.ptnr2_pdbx_PDB_ins_code"])
              val cA2 = allCols (tbl, ["_struct_conn.ptnr2_label_atom_id", "_struct_conn.ptnr2_auth_atom_id"])
            in
              List.app (fn rowList =>
                let
                  val rv = Vector.fromList rowList
                  val ct = toUpperAscii (cifCellStr (rv, cType))
                in
                  if ct = "COVALE" orelse ct = "DISULF" orelse ct = "" then
                    let
                      val k1 = cifRowStr (rv, cC1) ^ "\000" ^ Int.toString (cifRowInt (rv, cS1, ~1))
                               ^ "\000" ^ cifCellStr (rv, cI1) ^ "\000" ^ cifRowStr (rv, cA1)
                      val k2 = cifRowStr (rv, cC2) ^ "\000" ^ Int.toString (cifRowInt (rv, cS2, ~1))
                               ^ "\000" ^ cifCellStr (rv, cI2) ^ "\000" ^ cifRowStr (rv, cA2)
                    in
                      case (StringMap.find (!atomLookup, k1), StringMap.find (!atomLookup, k2)) of
                        (SOME a, SOME b) =>
                          if a <> b then
                            let val nextC = !conectCnt + 1
                            in
                              if nextC > #maxBonds lim then
                                ChemError.fail (ChemError.LimitExceeded, "MMCIF-MAX-CONN",
                                  "mmCIF _struct_conn count exceeds maxBonds")
                              else
                                (conectCnt := nextC;
                                 conectRev := (Int.min (a, b), Int.max (a, b)) :: !conectRev)
                            end
                          else ()
                      | _ => ()
                    end
                  else ()
                end) (#rows tbl)
            end

      val rawModels =
        Vector.tabulate (DynArray.length modelArr, fn i => freezeModel (DynArray.sub (modelArr, i)))
      val finalModels = applySsRanges (List.rev (!ssRangesRev), rawModels)
    in
      {
        id = entryId,
        title = title,
        models = finalModels,
        spaceGroup = sg,
        unitCell = unitCell,
        conect = dedupConect (!conectRev)
      }
    end

  fun parseMmcif (s : string) : structure_bio =
    parseMmcifWith ChemLimits.defaults s

  fun toMmcif (st : structure_bio) : string =
    let
      val blkName =
        let
          val t = trim (#id st)
          val clean =
            String.map (fn c =>
              if (c >= #"a" andalso c <= #"z")
                 orelse (c >= #"A" andalso c <= #"Z")
                 orelse (c >= #"0" andalso c <= #"9")
                 orelse c = #"_" orelse c = #"-" then c
              else #"_") t
        in if clean = "" then "structure" else clean
        end
      val itemsRev = ref ([] : ChemCif.item list)
      fun addTag (tag, s) =
        itemsRev := ChemCif.TagItem (tag, ChemCif.VScalar s) :: !itemsRev
      val () = addTag ("_entry.id", blkName)
      val () =
        if trim (#title st) <> "" then addTag ("_struct.title", trim (#title st)) else ()
      val () =
        case #unitCell st of
          NONE => ()
        | SOME {a, b, c, alpha, beta, gamma} =>
            (addTag ("_cell.length_a", fmtRealPlain (4, a));
             addTag ("_cell.length_b", fmtRealPlain (4, b));
             addTag ("_cell.length_c", fmtRealPlain (4, c));
             addTag ("_cell.angle_alpha", fmtRealPlain (3, alpha));
             addTag ("_cell.angle_beta", fmtRealPlain (3, beta));
             addTag ("_cell.angle_gamma", fmtRealPlain (3, gamma)))
      val () =
        case #spaceGroup st of
          NONE => ()
        | SOME sg => addTag ("_symmetry.space_group_name_H-M", sg)

      (* Collect secondary structure runs from model 0 *)
      val confRowsRev = ref ([] : ChemCif.value list list)
      val sheetRowsRev = ref ([] : ChemCif.value list list)
      val () =
        if Vector.length (#models st) > 0 then
          let
            val m0 = Vector.sub (#models st, 0)
            val confIdx = ref 1
            val sheetIdx = ref 1
            fun isConfSs ss =
              case ss of
                HelixAlpha => true
              | Helix310 => true
              | HelixPi => true
              | Turn => true
              | _ => false
            fun confTypeName ss =
              case ss of
                HelixAlpha => "HELX_P"
              | Helix310 => "HELX_RH_3T_P"
              | HelixPi => "HELX_RH_PI_P"
              | Turn => "TURN_TY1_P"
              | _ => "HELX_P"
            fun scanChain (ch : chain) =
              let
                val cidVal = if #id ch = "" then ChemCif.VInapplicable else ChemCif.VScalar (#id ch)
                val rv = #residues ch
                val n = Vector.length rv
                fun findRunEnd (i, ss) =
                  if i + 1 < n andalso not (#isHet (Vector.sub (rv, i + 1)))
                     andalso #secStruct (Vector.sub (rv, i + 1)) = ss
                  then findRunEnd (i + 1, ss)
                  else i
                fun walk i =
                  if i >= n then ()
                  else
                    let val r0 = Vector.sub (rv, i)
                    in
                      if #isHet r0 then walk (i + 1)
                      else if isConfSs (#secStruct r0) then
                        let
                          val j = findRunEnd (i, #secStruct r0)
                          val r1 = Vector.sub (rv, j)
                          val tp = confTypeName (#secStruct r0)
                          val ic1 = if #iCode r0 = "" then ChemCif.VUnknown else ChemCif.VScalar (#iCode r0)
                          val ic2 = if #iCode r1 = "" then ChemCif.VUnknown else ChemCif.VScalar (#iCode r1)
                        in
                          confRowsRev := [
                            ChemCif.VScalar tp,
                            ChemCif.VScalar (tp ^ Int.toString (!confIdx)),
                            cidVal,
                            ChemCif.VScalar (smlStrToAscii (Int.toString (#seqId r0))),
                            ic1,
                            cidVal,
                            ChemCif.VScalar (smlStrToAscii (Int.toString (#seqId r1))),
                            ic2
                          ] :: !confRowsRev;
                          confIdx := !confIdx + 1;
                          walk (j + 1)
                        end
                      else if #secStruct r0 = StrandBeta then
                        let
                          val j = findRunEnd (i, StrandBeta)
                          val r1 = Vector.sub (rv, j)
                          val ic1 = if #iCode r0 = "" then ChemCif.VUnknown else ChemCif.VScalar (#iCode r0)
                          val ic2 = if #iCode r1 = "" then ChemCif.VUnknown else ChemCif.VScalar (#iCode r1)
                        in
                          sheetRowsRev := [
                            ChemCif.VScalar "A",
                            ChemCif.VScalar (Int.toString (!sheetIdx)),
                            cidVal,
                            ChemCif.VScalar (smlStrToAscii (Int.toString (#seqId r0))),
                            ic1,
                            cidVal,
                            ChemCif.VScalar (smlStrToAscii (Int.toString (#seqId r1))),
                            ic2
                          ] :: !sheetRowsRev;
                          sheetIdx := !sheetIdx + 1;
                          walk (j + 1)
                        end
                      else walk (i + 1)
                    end
              in
                walk 0
              end
          in
            Vector.app scanChain (#chains m0)
          end
        else ()

      val () =
        if not (List.null (!confRowsRev)) then
          itemsRev := ChemCif.LoopItem {
            tags = [
              "_struct_conf.conf_type_id",
              "_struct_conf.id",
              "_struct_conf.beg_auth_asym_id",
              "_struct_conf.beg_auth_seq_id",
              "_struct_conf.pdbx_beg_PDB_ins_code",
              "_struct_conf.end_auth_asym_id",
              "_struct_conf.end_auth_seq_id",
              "_struct_conf.pdbx_end_PDB_ins_code"
            ],
            rows = List.rev (!confRowsRev)
          } :: !itemsRev
        else ()

      val () =
        if not (List.null (!sheetRowsRev)) then
          itemsRev := ChemCif.LoopItem {
            tags = [
              "_struct_sheet_range.sheet_id",
              "_struct_sheet_range.id",
              "_struct_sheet_range.beg_auth_asym_id",
              "_struct_sheet_range.beg_auth_seq_id",
              "_struct_sheet_range.pdbx_beg_PDB_ins_code",
              "_struct_sheet_range.end_auth_asym_id",
              "_struct_sheet_range.end_auth_seq_id",
              "_struct_sheet_range.pdbx_end_PDB_ins_code"
            ],
            rows = List.rev (!sheetRowsRev)
          } :: !itemsRev
        else ()

      val atomRowsRev = ref ([] : ChemCif.value list list)
      val atomIdx = ref 1
      val serialInfo : (string * int * string * string) IntMap.map ref = ref IntMap.empty

      val () =
        Vector.appi (fn (mIdx, mdl) =>
          Vector.app (fn ch =>
            let val cidV = if #id ch = "" then ChemCif.VInapplicable else ChemCif.VScalar (#id ch)
            in
              Vector.app (fn res =>
                let
                  val grp = if #isHet res then "HETATM" else "ATOM"
                  val rName = if #name res = "" then "UNK" else #name res
                  val seqS = smlStrToAscii (Int.toString (#seqId res))
                  val icV = if #iCode res = "" then ChemCif.VUnknown else ChemCif.VScalar (#iCode res)
                in
                  Vector.app (fn at =>
                    let
                      val ser = if #serial at > 0 then #serial at else !atomIdx
                      val () = atomIdx := !atomIdx + 1
                      val elemS =
                        if trim (#element at) <> "" then toUpperAscii (trim (#element at))
                        else if #atomicNum at > 0 then toUpperAscii (ChemElement.symbol (#atomicNum at))
                        else "X"
                      val aName = if trim (#name at) = "" then elemS else trim (#name at)
                      val altV = if #altLoc at = "" then ChemCif.VInapplicable else ChemCif.VScalar (#altLoc at)
                      val chgV = if #charge at = "" then ChemCif.VUnknown else ChemCif.VScalar (#charge at)
                      val () =
                        if mIdx = 0 then
                          serialInfo := IntMap.insert (!serialInfo, ser, (#id ch, #seqId res, #iCode res, aName))
                        else ()
                    in
                      atomRowsRev := [
                        ChemCif.VScalar grp,
                        ChemCif.VScalar (smlStrToAscii (Int.toString ser)),
                        ChemCif.VScalar elemS,
                        ChemCif.VScalar aName,
                        altV,
                        ChemCif.VScalar rName,
                        cidV,
                        ChemCif.VScalar seqS,
                        ChemCif.VScalar rName,
                        cidV,
                        ChemCif.VScalar seqS,
                        icV,
                        ChemCif.VScalar (fmtRealPlain (3, #x (#pos at))),
                        ChemCif.VScalar (fmtRealPlain (3, #y (#pos at))),
                        ChemCif.VScalar (fmtRealPlain (3, #z (#pos at))),
                        ChemCif.VScalar (fmtRealPlain (2, #occupancy at)),
                        ChemCif.VScalar (fmtRealPlain (2, #bFactor at)),
                        chgV,
                        ChemCif.VScalar (smlStrToAscii (Int.toString (#id mdl)))
                      ] :: !atomRowsRev
                    end) (#atoms res)
                end) (#residues ch)
            end) (#chains mdl)) (#models st)

      val () =
        if not (List.null (!atomRowsRev)) then
          itemsRev := ChemCif.LoopItem {
            tags = [
              "_atom_site.group_PDB",
              "_atom_site.id",
              "_atom_site.type_symbol",
              "_atom_site.label_atom_id",
              "_atom_site.label_alt_id",
              "_atom_site.label_comp_id",
              "_atom_site.label_asym_id",
              "_atom_site.label_seq_id",
              "_atom_site.auth_comp_id",
              "_atom_site.auth_asym_id",
              "_atom_site.auth_seq_id",
              "_atom_site.pdbx_PDB_ins_code",
              "_atom_site.Cartn_x",
              "_atom_site.Cartn_y",
              "_atom_site.Cartn_z",
              "_atom_site.occupancy",
              "_atom_site.B_iso_or_equiv",
              "_atom_site.pdbx_formal_charge",
              "_atom_site.pdbx_PDB_model_num"
            ],
            rows = List.rev (!atomRowsRev)
          } :: !itemsRev
        else ()

      val connRowsRev = ref ([] : ChemCif.value list list)
      val () =
        List.app (fn (s1, s2) =>
          case (IntMap.find (!serialInfo, s1), IntMap.find (!serialInfo, s2)) of
            (SOME (c1, seq1, ic1, a1), SOME (c2, seq2, ic2, a2)) =>
              connRowsRev := [
                ChemCif.VScalar "covale",
                if c1 = "" then ChemCif.VInapplicable else ChemCif.VScalar c1,
                ChemCif.VScalar (smlStrToAscii (Int.toString seq1)),
                if ic1 = "" then ChemCif.VUnknown else ChemCif.VScalar ic1,
                ChemCif.VScalar a1,
                if c2 = "" then ChemCif.VInapplicable else ChemCif.VScalar c2,
                ChemCif.VScalar (smlStrToAscii (Int.toString seq2)),
                if ic2 = "" then ChemCif.VUnknown else ChemCif.VScalar ic2,
                ChemCif.VScalar a2
              ] :: !connRowsRev
          | _ => ()) (#conect st)

      val () =
        if not (List.null (!connRowsRev)) then
          itemsRev := ChemCif.LoopItem {
            tags = [
              "_struct_conn.conn_type_id",
              "_struct_conn.ptnr1_auth_asym_id",
              "_struct_conn.ptnr1_auth_seq_id",
              "_struct_conn.pdbx_ptnr1_PDB_ins_code",
              "_struct_conn.ptnr1_label_atom_id",
              "_struct_conn.ptnr2_auth_asym_id",
              "_struct_conn.ptnr2_auth_seq_id",
              "_struct_conn.pdbx_ptnr2_PDB_ins_code",
              "_struct_conn.ptnr2_label_atom_id"
            ],
            rows = List.rev (!connRowsRev)
          } :: !itemsRev
        else ()
    in
      ChemCif.toString {
        version = "1.1",
        blocks = [{
          name = blkName,
          items = List.rev (!itemsRev),
          saveFrames = []
        }]
      }
    end

  (* ---- CHARMM / NAMD DCD Binary Trajectory I/O ---- *)

  fun readI32Inf (ord : Binary.order, v : Word8Vector.vector, off : int) : IntInf.int =
    let
      val w = Binary.getU32 ord (v, off)
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
      val u = IntInf.+ (IntInf.* (IntInf.fromInt hi, IntInf.fromInt 65536), IntInf.fromInt lo)
    in
      if hi >= 32768 then IntInf.- (u, IntInf.* (IntInf.fromInt 65536, IntInf.fromInt 65536))
      else u
    end

  fun readDcd (lim : ChemLimits.limits) (data : Word8Vector.vector) : dcd_trajectory =
    let
      val () = ChemLimits.validate lim
      val nBytes = Word8Vector.length data
      val () =
        if IntInf.> (IntInf.fromInt nBytes, #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "DCD-INPUT-BYTES",
            "DCD input exceeds maxInputBytes")
        else if nBytes < 92 then
          ChemError.fail (ChemError.Format, "DCD-TRUNCATED",
            "DCD buffer smaller than 92-byte header")
        else ()

      val ord =
        let
          val le0 = readI32Inf (Binary.LittleEndian, data, 0)
          val be0 = readI32Inf (Binary.BigEndian, data, 0)
        in
          if le0 = IntInf.fromInt 84 then Binary.LittleEndian
          else if be0 = IntInf.fromInt 84 then Binary.BigEndian
          else ChemError.fail (ChemError.Format, "DCD-HEADER-LEN",
            "invalid DCD Fortran header record length")
        end

      val () =
        if readI32Inf (ord, data, 88) <> IntInf.fromInt 84 then
          ChemError.fail (ChemError.Format, "DCD-HEADER-TRAILER",
            "mismatched DCD header record trailer")
        else ()

      val magic = Binary.fourcc (data, 4)
      val () =
        if magic <> "CORD" andalso magic <> "VELD" then
          ChemError.fail (ChemError.Format, "DCD-MAGIC",
            "expected 'CORD' or 'VELD' magic in DCD header")
        else ()

      val nSetsInf = readI32Inf (ord, data, 8)
      val nFixedInf = readI32Inf (ord, data, 40)
      val () =
        if nFixedInf <> IntInf.fromInt 0 then
          ChemError.fail (ChemError.Unsupported, "DCD-FIXED-ATOMS",
            "DCD trajectories with fixed atoms are not supported")
        else ()

      val deltaTRaw = BinaryFloat.getF32 ord (data, 44)
      val deltaT = if Real.isFinite deltaTRaw then deltaTRaw else 0.0
      val hasUnitCell = (readI32Inf (ord, data, 48) <> IntInf.fromInt 0)

      (* Record 2: title block *)
      val posTitle = 92
      val () =
        if posTitle + 8 > nBytes then
          ChemError.fail (ChemError.Format, "DCD-TITLE-TRUNC",
            "truncated DCD title record")
        else ()
      val titleRecLenInf = readI32Inf (ord, data, posTitle)
      val () =
        if IntInf.< (titleRecLenInf, IntInf.fromInt 4)
           orelse IntInf.> (titleRecLenInf, IntInf.fromInt (nBytes - posTitle - 8))
        then ChemError.fail (ChemError.Format, "DCD-TITLE-LEN",
          "invalid DCD title record length")
        else ()
      val titleRecLen = IntInf.toInt titleRecLenInf
      val () =
        if readI32Inf (ord, data, posTitle + 4 + titleRecLen) <> titleRecLenInf then
          ChemError.fail (ChemError.Format, "DCD-TITLE-TRAILER",
            "mismatched DCD title record trailer")
        else ()

      (* Record 3: nAtoms *)
      val posNAtoms = posTitle + 8 + titleRecLen
      val () =
        if posNAtoms + 12 > nBytes then
          ChemError.fail (ChemError.Format, "DCD-NATOMS-TRUNC",
            "truncated DCD nAtoms record")
        else if readI32Inf (ord, data, posNAtoms) <> IntInf.fromInt 4
                orelse readI32Inf (ord, data, posNAtoms + 8) <> IntInf.fromInt 4
        then ChemError.fail (ChemError.Format, "DCD-NATOMS-REC",
          "invalid DCD nAtoms Fortran record")
        else ()

      val nAtomsInf = readI32Inf (ord, data, posNAtoms + 4)
      val frameStartPos = posNAtoms + 12

      (* Strict IntInf pre-allocation limit & bomb checks *)
      val () =
        if IntInf.< (nSetsInf, IntInf.fromInt 0) orelse IntInf.< (nAtomsInf, IntInf.fromInt 0) then
          ChemError.fail (ChemError.Format, "DCD-NEG-DIM",
            "negative nSets or nAtoms in DCD header")
        else if IntInf.> (nAtomsInf, IntInf.fromInt (#maxAtoms lim)) then
          ChemError.fail (ChemError.LimitExceeded, "DCD-MAX-ATOMS",
            "DCD nAtoms exceeds maxAtoms")
        else if IntInf.> (IntInf.* (IntInf.max (IntInf.fromInt 1, nAtomsInf), nSetsInf),
                          IntInf.* (IntInf.fromInt (#maxAtoms lim), IntInf.fromInt (#maxConformers lim)))
        then
          ChemError.fail (ChemError.LimitExceeded, "DCD-MAX-COORDS",
            "DCD nAtoms * nSets exceeds maxAtoms * maxConformers")
        else ()

      val ucBytesInf = if hasUnitCell then IntInf.fromInt 56 else IntInf.fromInt 0
      val coordRecBytesInf = IntInf.+ (IntInf.fromInt 8, IntInf.* (IntInf.fromInt 4, nAtomsInf))
      val perFrameBytesInf = IntInf.+ (ucBytesInf, IntInf.* (IntInf.fromInt 3, coordRecBytesInf))
      val totalFrameBytesInf = IntInf.* (nSetsInf, perFrameBytesInf)
      val remBytesInf = IntInf.fromInt (nBytes - frameStartPos)

      val () =
        if IntInf.> (totalFrameBytesInf, #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "DCD-FRAMES-LIMIT",
            "DCD coordinate payload exceeds maxInputBytes")
        else if IntInf.> (totalFrameBytesInf, remBytesInf) then
          ChemError.fail (ChemError.Format, "DCD-TRUNCATED",
            "DCD trajectory data truncated before expected frame count")
        else ()

      val nSets = IntInf.toInt nSetsInf
      val nAtoms = IntInf.toInt nAtomsInf
      val coordPayloadLenInf = IntInf.* (IntInf.fromInt 4, nAtomsInf)

      fun readCoordArray (pos : int) : real vector * int =
        let
          val len0 = readI32Inf (ord, data, pos)
          val payloadStart = pos + 4
          val trailerPos = payloadStart + 4 * nAtoms
          val len1 = readI32Inf (ord, data, trailerPos)
          val () =
            if len0 <> coordPayloadLenInf orelse len1 <> coordPayloadLenInf then
              ChemError.fail (ChemError.Format, "DCD-COORD-REC",
                "invalid DCD coordinate Fortran record length")
            else ()
          val vec = Vector.tabulate (nAtoms, fn i =>
            let val v = BinaryFloat.getF32 ord (data, payloadStart + 4 * i)
            in
              if Real.isFinite v then v
              else ChemError.fail (ChemError.Format, "DCD-NONFINITE",
                "non-finite coordinate in DCD frame")
            end)
        in
          (vec, trailerPos + 4)
        end

      fun decodeAngle (v : real) : real =
        if not (Real.isFinite v) then
          ChemError.fail (ChemError.Format, "DCD-NONFINITE",
            "non-finite unit cell angle in DCD frame")
        else if Real.abs v <= 1.0 then
          Math.acos v * (180.0 / Math.pi)
        else v

      fun checkFiniteLen (v : real) : real =
        if Real.isFinite v then v
        else ChemError.fail (ChemError.Format, "DCD-NONFINITE",
          "non-finite unit cell length in DCD frame")

      fun readFrames (f : int, pos : int, framesRev, ucRev) =
        if f >= nSets then
          {
            nAtoms = nAtoms,
            frames = Vector.fromList (List.rev framesRev),
            unitCells = Vector.fromList (List.rev ucRev),
            deltaT = deltaT
          }
        else
          let
            val (ucOpt, pos1) =
              if not hasUnitCell then (NONE, pos)
              else
                let
                  val len0 = readI32Inf (ord, data, pos)
                  val len1 = readI32Inf (ord, data, pos + 52)
                  val () =
                    if len0 <> IntInf.fromInt 48 orelse len1 <> IntInf.fromInt 48 then
                      ChemError.fail (ChemError.Format, "DCD-UC-REC",
                        "invalid DCD unit cell Fortran record")
                    else ()
                  val a = checkFiniteLen (BinaryFloat.getF64 ord (data, pos + 4))
                  val gRaw = BinaryFloat.getF64 ord (data, pos + 12)
                  val b = checkFiniteLen (BinaryFloat.getF64 ord (data, pos + 20))
                  val bRaw = BinaryFloat.getF64 ord (data, pos + 28)
                  val aRaw = BinaryFloat.getF64 ord (data, pos + 36)
                  val c = checkFiniteLen (BinaryFloat.getF64 ord (data, pos + 44))
                in
                  (SOME (a, b, c, decodeAngle aRaw, decodeAngle bRaw, decodeAngle gRaw), pos + 56)
                end
            val (xs, pos2) = readCoordArray pos1
            val (ys, pos3) = readCoordArray pos2
            val (zs, pos4) = readCoordArray pos3
            val pts = Vector.tabulate (nAtoms, fn i =>
              Geom3d.pt3 (Vector.sub (xs, i), Vector.sub (ys, i), Vector.sub (zs, i)))
          in
            readFrames (f + 1, pos4, pts :: framesRev, ucOpt :: ucRev)
          end
    in
      readFrames (0, frameStartPos, [], [])
    end

  fun writeDcd (traj : dcd_trajectory) : Word8Vector.vector =
    let
      val nAtoms = #nAtoms traj
      val frames = #frames traj
      val nSets = Vector.length frames
      val ucs = #unitCells traj
      val nUcs = Vector.length ucs
      val () =
        if nAtoms < 0 then
          ChemError.fail (ChemError.Format, "DCD-WRITE-NATOMS",
            "DCD nAtoms must be non-negative")
        else if nUcs <> 0 andalso nUcs <> nSets then
          ChemError.fail (ChemError.Format, "DCD-WRITE-UC-LEN",
            "DCD unitCells vector length must equal frames length or 0")
        else ()
      val () =
        Vector.app (fn f =>
          if Vector.length f <> nAtoms then
            ChemError.fail (ChemError.Format, "DCD-WRITE-FRAME-LEN",
              "DCD frame length does not match nAtoms")
          else ()) frames

      val hasUnitCell =
        nUcs = nSets andalso Vector.exists Option.isSome ucs
      val ord = Binary.LittleEndian
      val buf = ByteBuf.new 512

      fun pushI32 (n : int) : unit =
        ByteBuf.pushU32 ord (buf, Word32.fromInt n)

      (* Header record: 84 bytes *)
      val () = pushI32 84
      val () = ByteBuf.pushFourcc (buf, "CORD")
      val () = pushI32 nSets       (* icntrl[0] = NFILE *)
      val () = pushI32 0           (* icntrl[1] = NPRIV *)
      val () = pushI32 1           (* icntrl[2] = NSAVC *)
      val () = pushI32 nSets       (* icntrl[3] = NSTEP *)
      val () = pushI32 0           (* icntrl[4] *)
      val () = pushI32 0           (* icntrl[5] *)
      val () = pushI32 0           (* icntrl[6] *)
      val () = pushI32 0           (* icntrl[7] *)
      val () = pushI32 0           (* icntrl[8] = NFREAT *)
      val () = ByteBuf.pushF32 ord (buf, #deltaT traj) (* icntrl[9] = DELTA *)
      val () = pushI32 (if hasUnitCell then 1 else 0)  (* icntrl[10] = QCRYS *)
      val () = pushI32 0           (* icntrl[11] *)
      val () = pushI32 0           (* icntrl[12] *)
      val () = pushI32 0           (* icntrl[13] *)
      val () = pushI32 0           (* icntrl[14] *)
      val () = pushI32 0           (* icntrl[15] *)
      val () = pushI32 0           (* icntrl[16] *)
      val () = pushI32 0           (* icntrl[17] *)
      val () = pushI32 0           (* icntrl[18] *)
      val () = pushI32 24          (* icntrl[19] = CHARMM version *)
      val () = pushI32 84

      (* Title record: 84 bytes *)
      val titleStr = padRight (80, "REMARKS Created by Rune ChemBio")
      val () = pushI32 84
      val () = pushI32 1
      val () = ByteBuf.pushString (buf, titleStr)
      val () = pushI32 84

      (* nAtoms record: 4 bytes *)
      val () = pushI32 4
      val () = pushI32 nAtoms
      val () = pushI32 4

      val degToRad = Math.pi / 180.0
      val coordRecBytes = 4 * nAtoms

      fun writeFrame fi =
        if fi >= nSets then ()
        else
          let
            val pts = Vector.sub (frames, fi)
            val () =
              if hasUnitCell then
                let
                  val (a, b, c, al, be, ga) =
                    case Vector.sub (ucs, fi) of
                      SOME uc => uc
                    | NONE => (0.0, 0.0, 0.0, 90.0, 90.0, 90.0)
                in
                  pushI32 48;
                  ByteBuf.pushF64 ord (buf, a);
                  ByteBuf.pushF64 ord (buf, Math.cos (ga * degToRad));
                  ByteBuf.pushF64 ord (buf, b);
                  ByteBuf.pushF64 ord (buf, Math.cos (be * degToRad));
                  ByteBuf.pushF64 ord (buf, Math.cos (al * degToRad));
                  ByteBuf.pushF64 ord (buf, c);
                  pushI32 48
                end
              else ()
            fun writeAxis sel =
              let
                fun lp i =
                  if i >= nAtoms then ()
                  else (ByteBuf.pushF32 ord (buf, sel (Vector.sub (pts, i))); lp (i + 1))
              in
                pushI32 coordRecBytes;
                lp 0;
                pushI32 coordRecBytes
              end
          in
            writeAxis #x;
            writeAxis #y;
            writeAxis #z;
            writeFrame (fi + 1)
          end
      val () = writeFrame 0
    in
      ByteBuf.toVector buf
    end

  (* ---- Structural Biology Analyses ---- *)

  fun resToOneLetter (resName : string) : string option =
    let val r = toUpperAscii (trim resName)
    in
      if r = "ALA" then SOME "A"
      else if r = "ARG" then SOME "R"
      else if r = "ASN" then SOME "N"
      else if r = "ASP" then SOME "D"
      else if r = "CYS" orelse r = "CYX" orelse r = "CYM" then SOME "C"
      else if r = "GLN" then SOME "Q"
      else if r = "GLU" orelse r = "GLH" then SOME "E"
      else if r = "GLY" then SOME "G"
      else if r = "HIS" orelse r = "HID" orelse r = "HIE" orelse r = "HIP"
              orelse r = "HSD" orelse r = "HSE" orelse r = "HSP" then SOME "H"
      else if r = "ILE" then SOME "I"
      else if r = "LEU" then SOME "L"
      else if r = "LYS" orelse r = "LYN" then SOME "K"
      else if r = "MET" orelse r = "MSE" then SOME "M"
      else if r = "PHE" then SOME "F"
      else if r = "PRO" then SOME "P"
      else if r = "SER" then SOME "S"
      else if r = "THR" then SOME "T"
      else if r = "TRP" then SOME "W"
      else if r = "TYR" then SOME "Y"
      else if r = "VAL" then SOME "V"
      else if r = "SEC" then SOME "U"
      else if r = "PYL" then SOME "O"
      else if r = "ASX" then SOME "B"
      else if r = "GLX" then SOME "Z"
      else if r = "UNK" then SOME "X"
      else if r = "A" orelse r = "DA" orelse r = "ADE" orelse r = "RA" then SOME "A"
      else if r = "C" orelse r = "DC" orelse r = "CYT" orelse r = "RC" then SOME "C"
      else if r = "G" orelse r = "DG" orelse r = "GUA" orelse r = "RG" then SOME "G"
      else if r = "U" orelse r = "URA" orelse r = "RU" then SOME "U"
      else if r = "T" orelse r = "DT" orelse r = "THY" then SOME "T"
      else if r = "I" orelse r = "DI" then SOME "I"
      else if r = "HOH" orelse r = "WAT" orelse r = "DOD" then NONE
      else SOME "X"
    end

  fun fasta (st : structure_bio) : (string * string) list =
    if Vector.length (#models st) = 0 then []
    else
      let
        val m0 = Vector.sub (#models st, 0)
        fun chainSeq (ch : chain) : (string * string) option =
          let
            val buf = CharBuf.new 64
            val () =
              Vector.app (fn res =>
                let val rn = toUpperAscii (trim (#name res))
                in
                  if #isHet res andalso rn <> "MSE" then ()
                  else
                    case resToOneLetter rn of
                      SOME code => CharBuf.pushString (buf, code)
                    | NONE => ()
                end) (#residues ch)
            val seq = CharBuf.toString buf
          in
            if seq = "" then NONE else SOME (#id ch, seq)
          end
      in
        List.mapPartial chainSeq (Vector.foldr op:: [] (#chains m0))
      end

  fun findBackboneAtomPos (res : residue, targetName : string) : Geom3d.point3 option =
    let
      val atoms = #atoms res
      val n = Vector.length atoms
      fun search (i, fallback) =
        if i >= n then fallback
        else
          let val at = Vector.sub (atoms, i)
          in
            if trim (#name at) = targetName then
              if #altLoc at = "" orelse #altLoc at = "A" then SOME (#pos at)
              else
                case fallback of
                  NONE => search (i + 1, SOME (#pos at))
                | SOME _ => search (i + 1, fallback)
            else search (i + 1, fallback)
          end
    in
      search (0, NONE)
    end

  val radToDeg = 180.0 / Math.pi
  val degToRad = Math.pi / 180.0
  val peptideBondMaxDist = 2.5

  fun ramachandran (m : model)
      : {chainId : string, seqId : int, resName : string,
         phiDeg : real option, psiDeg : real option, omegaDeg : real option} list =
    let
      val accRev = ref []
      fun processChain (ch : chain) =
        let
          val cid = #id ch
          val polyRes =
            Vector.fromList
              (List.filter (fn r =>
                 not (#isHet r) orelse toUpperAscii (trim (#name r)) = "MSE")
                 (Vector.foldr op:: [] (#residues ch)))
          val n = Vector.length polyRes
          val bbs = Vector.tabulate (n, fn i =>
            let val r = Vector.sub (polyRes, i)
            in (findBackboneAtomPos (r, "N"),
                findBackboneAtomPos (r, "CA"),
                findBackboneAtomPos (r, "C"))
            end)
          fun connectedPrev i =
            if i <= 0 then false
            else
              case (#3 (Vector.sub (bbs, i - 1)), #1 (Vector.sub (bbs, i))) of
                (SOME cPrev, SOME nCur) => Geom3d.dist3 (cPrev, nCur) <= peptideBondMaxDist
              | _ => false
          fun walk i =
            if i >= n then ()
            else
              let
                val r = Vector.sub (polyRes, i)
                val (nOpt, caOpt, cOpt) = Vector.sub (bbs, i)
                val prevConn = connectedPrev i
                val nextConn = i + 1 < n andalso connectedPrev (i + 1)
                fun finiteDeg (a : real) : real option =
                  if Real.isFinite a then SOME (a * radToDeg) else NONE
                val phi =
                  if not prevConn then NONE
                  else
                    case (#3 (Vector.sub (bbs, i - 1)), nOpt, caOpt, cOpt) of
                      (SOME c0, SOME n1, SOME ca1, SOME c1) =>
                        finiteDeg (Geom3d.dihedral3 (c0, n1, ca1, c1))
                    | _ => NONE
                val psi =
                  if not nextConn then NONE
                  else
                    case (nOpt, caOpt, cOpt, #1 (Vector.sub (bbs, i + 1))) of
                      (SOME n1, SOME ca1, SOME c1, SOME n2) =>
                        finiteDeg (Geom3d.dihedral3 (n1, ca1, c1, n2))
                    | _ => NONE
                val omega =
                  if not prevConn then NONE
                  else
                    case (#2 (Vector.sub (bbs, i - 1)), #3 (Vector.sub (bbs, i - 1)), nOpt, caOpt) of
                      (SOME ca0, SOME c0, SOME n1, SOME ca1) =>
                        finiteDeg (Geom3d.dihedral3 (ca0, c0, n1, ca1))
                    | _ => NONE
              in
                accRev := {
                  chainId = cid,
                  seqId = #seqId r,
                  resName = #name r,
                  phiDeg = phi,
                  psiDeg = psi,
                  omegaDeg = omega
                } :: !accRev;
                walk (i + 1)
              end
        in
          walk 0
        end
    in
      Vector.app processChain (#chains m);
      List.rev (!accRev)
    end

  (* ---- Kabsch-Sander (1983) DSSP Secondary Structure Assignment ---- *)

  fun assignSecondaryStructure (m : model) : model =
    let
      type flat_res = {
        chainIdx : int,
        resIdx : int,
        isPro : bool,
        isHet : bool,
        nPos : Geom3d.point3 option,
        caPos : Geom3d.point3 option,
        cPos : Geom3d.point3 option,
        oPos : Geom3d.point3 option,
        hPos : Geom3d.point3 option,
        contPrev : bool
      }

      val chains = #chains m
      val nChains = Vector.length chains
      val flatDyn : flat_res DynArray.t = DynArray.new (64, {
        chainIdx = 0, resIdx = 0, isPro = false, isHet = true,
        nPos = NONE, caPos = NONE, cPos = NONE, oPos = NONE, hPos = NONE, contPrev = false
      })
      val idxMap = Array.tabulate (nChains, fn ci =>
        Array.array (Vector.length (#residues (Vector.sub (chains, ci))), ~1))

      fun buildFlat ci =
        if ci >= nChains then ()
        else
          let
            val ch = Vector.sub (chains, ci)
            val rv = #residues ch
            val nr = Vector.length rv
            fun loopRes (ri, prevOpt) =
              if ri >= nr then ()
              else
                let
                  val r = Vector.sub (rv, ri)
                  val rName = toUpperAscii (trim (#name r))
                  val isHet = #isHet r andalso rName <> "MSE"
                  val nOpt = findBackboneAtomPos (r, "N")
                  val caOpt = findBackboneAtomPos (r, "CA")
                  val cOpt = findBackboneAtomPos (r, "C")
                  val oOpt = findBackboneAtomPos (r, "O")
                in
                  if isHet orelse not (Option.isSome nOpt andalso Option.isSome caOpt
                                       andalso Option.isSome cOpt andalso Option.isSome oOpt)
                  then loopRes (ri + 1, NONE)
                  else
                    let
                      val nP = valOf nOpt
                      val (contPrev, hOpt) =
                        case prevOpt of
                          NONE => (false, NONE)
                        | SOME (cPrev, oPrev) =>
                            if Geom3d.dist3 (cPrev, nP) <= peptideBondMaxDist then
                              let
                                val coDiff = Geom3d.diff3 (cPrev, oPrev)
                                val h =
                                  if rName = "PRO" orelse Geom3d.norm3 coDiff < 1.0e~6 then NONE
                                  else SOME (Geom3d.add3 (nP, Geom3d.normalize3 coDiff))
                              in
                                (true, h)
                              end
                            else (false, NONE)
                      val fIdx = DynArray.length flatDyn
                    in
                      DynArray.push (flatDyn, {
                        chainIdx = ci,
                        resIdx = ri,
                        isPro = (rName = "PRO"),
                        isHet = false,
                        nPos = nOpt,
                        caPos = caOpt,
                        cPos = cOpt,
                        oPos = oOpt,
                        hPos = hOpt,
                        contPrev = contPrev
                      });
                      Array.update (Array.sub (idxMap, ci), ri, fIdx);
                      loopRes (ri + 1, SOME (valOf cOpt, valOf oOpt))
                    end
                end
          in
            loopRes (0, NONE);
            buildFlat (ci + 1)
          end
      val () = buildFlat 0

      val nFlat = DynArray.length flatDyn
    in
      if nFlat = 0 then m
      else
        let
          val flat = DynArray.toVector flatDyn
          val oPts = Vector.tabulate (nFlat, fn i => (i, valOf (#oPos (Vector.sub (flat, i)))))
          val oGrid = Geom3dSpatial.buildCellGrid 6.5 oPts

          (* For each donor i, find up to 2 lowest-energy acceptors j with E < ~0.5 kcal/mol *)
          val donorAcceptors = Array.array (nFlat, [] : int list)
          val hbConstant = 0.084 * 332.0

          fun clampDist d = if d < 0.5 then 0.5 else d

          fun computeHbonds i =
            if i >= nFlat then ()
            else
              let val di = Vector.sub (flat, i)
              in
                (case (#nPos di, #hPos di) of
                   (SOME nP, SOME hP) =>
                     let
                       val cands = Geom3dSpatial.queryRadius (oGrid, nP, 6.5)
                       val energies =
                         List.mapPartial (fn (j, _) =>
                           let val aj = Vector.sub (flat, j)
                           in
                             if j = i then NONE
                             else if #chainIdx di = #chainIdx aj andalso Int.abs (i - j) < 2 then NONE
                             else
                               let
                                 val cP = valOf (#cPos aj)
                                 val oP = valOf (#oPos aj)
                                 val rOn = clampDist (Geom3d.dist3 (oP, nP))
                                 val rCh = clampDist (Geom3d.dist3 (cP, hP))
                                 val rOh = clampDist (Geom3d.dist3 (oP, hP))
                                 val rNc = clampDist (Geom3d.dist3 (nP, cP))
                                 val e = hbConstant * (1.0 / rOn + 1.0 / rCh - 1.0 / rOh - 1.0 / rNc)
                               in
                                 if e < ~0.5 then SOME (j, e) else NONE
                               end
                           end) cands
                       val sorted = ListSort.sort (fn ((_, e1), (_, e2)) => Real.compare (e1, e2)) energies
                       val top2 =
                         case sorted of
                           (j1, _) :: (j2, _) :: _ => [j1, j2]
                         | (j1, _) :: _ => [j1]
                         | [] => []
                     in
                       Array.update (donorAcceptors, i, top2)
                     end
                 | _ => ());
                computeHbonds (i + 1)
              end
          val () = computeHbonds 0

          fun hasHbond (donor : int, acceptor : int) : bool =
            donor >= 0 andalso donor < nFlat
            andalso acceptor >= 0 andalso acceptor < nFlat
            andalso List.exists (fn j => j = acceptor) (Array.sub (donorAcceptors, donor))

          fun sameContinuousSpan (lo : int, hi : int) : bool =
            if lo < 0 orelse hi >= nFlat orelse lo >= hi then false
            else
              let
                val c0 = #chainIdx (Vector.sub (flat, lo))
                fun chk k =
                  if k > hi then true
                  else
                    let val fk = Vector.sub (flat, k)
                    in
                      #chainIdx fk = c0 andalso #contPrev fk andalso chk (k + 1)
                    end
              in
                chk (lo + 1)
              end

          val turn3 = Array.tabulate (nFlat, fn k =>
            sameContinuousSpan (k, k + 3) andalso hasHbond (k + 3, k))
          val turn4 = Array.tabulate (nFlat, fn k =>
            sameContinuousSpan (k, k + 4) andalso hasHbond (k + 4, k))
          val turn5 = Array.tabulate (nFlat, fn k =>
            sameContinuousSpan (k, k + 5) andalso hasHbond (k + 5, k))

          val isAlpha = Array.array (nFlat, false)
          val is310 = Array.array (nFlat, false)
          val isPi = Array.array (nFlat, false)
          val isBeta = Array.array (nFlat, false)
          val isTurn = Array.array (nFlat, false)
          val isBend = Array.array (nFlat, false)

          fun markRange (arr, lo, hi) =
            let
              fun lp k = if k > hi then () else (Array.update (arr, k, true); lp (k + 1))
            in
              lp (Int.max (0, lo))
            end

          fun markHelices k =
            if k >= nFlat - 1 then ()
            else
              (if Array.sub (turn4, k) andalso Array.sub (turn4, k + 1)
                  andalso sameContinuousSpan (k, k + 5)
               then markRange (isAlpha, k + 1, k + 4)
               else ();
               if Array.sub (turn3, k) andalso Array.sub (turn3, k + 1)
                  andalso sameContinuousSpan (k, k + 4)
               then markRange (is310, k + 1, k + 3)
               else ();
               if Array.sub (turn5, k) andalso Array.sub (turn5, k + 1)
                  andalso sameContinuousSpan (k, k + 6)
               then markRange (isPi, k + 1, k + 5)
               else ();
               if Array.sub (turn3, k) then markRange (isTurn, k + 1, k + 2) else ();
               if Array.sub (turn4, k) then markRange (isTurn, k + 1, k + 3) else ();
               if Array.sub (turn5, k) then markRange (isTurn, k + 1, k + 4) else ();
               markHelices (k + 1))
          val () = markHelices 0

          fun markBetaBridges () =
            let
              fun checkPair (i : int, j : int) : unit =
                if j < 0 orelse j >= nFlat orelse i = j then ()
                else
                  let
                    val fi = Vector.sub (flat, i)
                    val fj = Vector.sub (flat, j)
                    val sepOk = #chainIdx fi <> #chainIdx fj orelse Int.abs (i - j) >= 3
                  in
                    if sepOk then
                      let
                        val spanI = sameContinuousSpan (i - 1, i + 1)
                        val spanJ = sameContinuousSpan (j - 1, j + 1)
                        val para =
                          (spanJ andalso hasHbond (i, j - 1) andalso hasHbond (j + 1, i))
                          orelse (spanI andalso hasHbond (j, i - 1) andalso hasHbond (i + 1, j))
                        val anti =
                          (hasHbond (i, j) andalso hasHbond (j, i))
                          orelse (spanI andalso spanJ
                                  andalso hasHbond (i + 1, j - 1) andalso hasHbond (j + 1, i - 1))
                      in
                        if para orelse anti then
                          (Array.update (isBeta, i, true);
                           Array.update (isBeta, j, true))
                        else ()
                      end
                    else ()
                  end
              fun loopI i =
                if i >= nFlat then ()
                else
                  (List.app (fn acc => (checkPair (i, acc); checkPair (i, acc + 1)))
                     (Array.sub (donorAcceptors, i));
                   if i + 1 < nFlat then
                     List.app (fn acc => (checkPair (i, acc); checkPair (i, acc + 1)))
                       (Array.sub (donorAcceptors, i + 1))
                   else ();
                   loopI (i + 1))
            in
              loopI 0
            end
          val () = markBetaBridges ()

          val bendThreshRad = 70.0 * degToRad
          fun markBends i =
            if i >= nFlat - 2 then ()
            else
              (if i >= 2 andalso sameContinuousSpan (i - 2, i + 2) then
                 let
                   val p0 = valOf (#caPos (Vector.sub (flat, i - 2)))
                   val p1 = valOf (#caPos (Vector.sub (flat, i)))
                   val p2 = valOf (#caPos (Vector.sub (flat, i + 2)))
                   val v01 = Geom3d.diff3 (p1, p0)
                   val v12 = Geom3d.diff3 (p2, p1)
                 in
                   if Geom3d.norm3 v01 > 1.0e~6 andalso Geom3d.norm3 v12 > 1.0e~6 then
                     let val ang = Geom3d.angle3 (v01, v12)
                     in if Real.isFinite ang andalso ang > bendThreshRad then Array.update (isBend, i, true) else ()
                     end
                   else ()
                 end
               else ();
               markBends (i + 1))
          val () = markBends 0

          fun ssFor i =
            if Array.sub (isAlpha, i) then HelixAlpha
            else if Array.sub (isBeta, i) then StrandBeta
            else if Array.sub (is310, i) then Helix310
            else if Array.sub (isPi, i) then HelixPi
            else if Array.sub (isTurn, i) then Turn
            else if Array.sub (isBend, i) then Bend
            else Coil
        in
          {
            id = #id m,
            chains = Vector.tabulate (nChains, fn ci =>
              let val ch = Vector.sub (chains, ci)
              in
                {
                  id = #id ch,
                  residues = Vector.tabulate (Vector.length (#residues ch), fn ri =>
                    let
                      val r = Vector.sub (#residues ch, ri)
                      val fIdx = Array.sub (Array.sub (idxMap, ci), ri)
                    in
                      {
                        name = #name r,
                        seqId = #seqId r,
                        iCode = #iCode r,
                        isHet = #isHet r,
                        secStruct = if fIdx >= 0 then ssFor fIdx else Coil,
                        atoms = #atoms r
                      }
                    end)
                }
              end)
          }
        end
    end

  (* ---- Per-Residue Shrake-Rupley SASA via Geom3dSpatial ---- *)

  fun residueSasa {probeRadius : real, nSpherePoints : int} (m : model)
      : {chainId : string, seqId : int, resName : string, sasa : real} list =
    let
      val () =
        if not (Real.isFinite probeRadius) orelse probeRadius < 0.0 then
          ChemError.fail (ChemError.Format, "BIO-SASA-PROBE",
            "SASA probeRadius must be finite and >= 0.0")
        else if nSpherePoints < 1 then
          ChemError.fail (ChemError.Format, "BIO-SASA-PTS",
            "SASA nSpherePoints must be >= 1")
        else ()

      val resListRev = ref []
      val atomCoordsRev = ref []
      val atomRadiiRev = ref []
      val atomResIdxRev = ref []
      val resIdxRef = ref 0

      val () =
        Vector.app (fn ch =>
          Vector.app (fn res =>
            let
              val rIdx = !resIdxRef
              val () = resIdxRef := rIdx + 1
              val () = resListRev := (#id ch, #seqId res, #name res) :: !resListRev
            in
              Vector.app (fn at =>
                let
                  val z =
                    if #atomicNum at > 0 andalso #atomicNum at <= ChemElement.maxAtomicNum then
                      #atomicNum at
                    else
                      case ChemElement.bySymbol (#element at) of
                        SOME el => #atomicNum el
                      | NONE => 6
                  val vdw = if z = 0 then 1.7 else ChemElement.vdwRadius z
                  val r = vdw + probeRadius
                in
                  atomCoordsRev := #pos at :: !atomCoordsRev;
                  atomRadiiRev := r :: !atomRadiiRev;
                  atomResIdxRev := rIdx :: !atomResIdxRev
                end) (#atoms res)
            end) (#residues ch)) (#chains m)

      val nRes = !resIdxRef
      val resMeta = Vector.fromList (List.rev (!resListRev))
      val coords = Vector.fromList (List.rev (!atomCoordsRev))
      val radii = Vector.fromList (List.rev (!atomRadiiRev))
      val resIdxOfAtom = Vector.fromList (List.rev (!atomResIdxRev))
      val nAtoms = Vector.length coords
      val resSasa = Array.array (nRes, 0.0)
    in
      if nAtoms = 0 then
        List.tabulate (nRes, fn ri =>
          let val (cid, sid, rnm) = Vector.sub (resMeta, ri)
          in {chainId = cid, seqId = sid, resName = rnm, sasa = 0.0}
          end)
      else
        let
          val fourPi = 4.0 * Math.pi
          val goldenAngle = Math.pi * (3.0 - Math.sqrt 5.0)
          val nReal = Real.fromInt nSpherePoints
          val spherePts =
            Vector.tabulate (nSpherePoints, fn k =>
              let
                val z = 1.0 - (2.0 * Real.fromInt k + 1.0) / nReal
                val r = Math.sqrt (Real.max (0.0, 1.0 - z * z))
                val phi = Real.fromInt k * goldenAngle
              in
                (r * Math.cos phi, r * Math.sin phi, z)
              end)

          val radiiSq = Vector.tabulate (nAtoms, fn i =>
            let val r = Vector.sub (radii, i)
            in r * r
            end)
          val maxR = Vector.foldl Real.max 1.0 radii
          val indexed = Vector.tabulate (nAtoms, fn i => (i, Vector.sub (coords, i)))
          val grid = Geom3dSpatial.buildCellGrid (2.0 * maxR) indexed

          fun evalAtom i =
            if i >= nAtoms then ()
            else
              let
                val pi = Vector.sub (coords, i)
                val ri = Vector.sub (radii, i)
                val candRaw = Geom3dSpatial.queryRadius (grid, pi, ri + maxR)
                val nbrSpheres =
                  List.mapPartial (fn (j, _) =>
                    if j = i then NONE
                    else
                      let
                        val pj = Vector.sub (coords, j)
                        val rj = Vector.sub (radii, j)
                        val d = Geom3d.dist3 (pi, pj)
                      in
                        if d < ri + rj then SOME (pj, Vector.sub (radiiSq, j))
                        else NONE
                      end) candRaw

                fun isExposed (ux, uy, uz) =
                  let
                    val sx = #x pi + ri * ux
                    val sy = #y pi + ri * uy
                    val sz = #z pi + ri * uz
                    fun check [] = true
                      | check ((pj, rjSq) :: rest) =
                          let
                            val dx = sx - #x pj
                            val dy = sy - #y pj
                            val dz = sz - #z pj
                          in
                            if dx * dx + dy * dy + dz * dz < rjSq then false
                            else check rest
                          end
                  in
                    check nbrSpheres
                  end

                fun countExposed (k, acc) =
                  if k >= nSpherePoints then acc
                  else countExposed (k + 1,
                    if isExposed (Vector.sub (spherePts, k)) then acc + 1 else acc)

                val area = fourPi * ri * ri * (Real.fromInt (countExposed (0, 0)) / nReal)
                val rIdx = Vector.sub (resIdxOfAtom, i)
              in
                Array.update (resSasa, rIdx, Array.sub (resSasa, rIdx) + area);
                evalAtom (i + 1)
              end
          val () = evalAtom 0
        in
          List.tabulate (nRes, fn ri =>
            let val (cid, sid, rnm) = Vector.sub (resMeta, ri)
            in {chainId = cid, seqId = sid, resName = rnm, sasa = Array.sub (resSasa, ri)}
            end)
        end
    end

  (* ---- C-alpha Kabsch Superposition ---- *)

  fun collectCaByKey (m : model) : (string * Geom3d.point3) list =
    let
      val accRev = ref []
    in
      Vector.app (fn ch =>
        Vector.app (fn res =>
          if #isHet res andalso toUpperAscii (trim (#name res)) <> "MSE" then ()
          else
            case findBackboneAtomPos (res, "CA") of
              SOME p =>
                let val key = #id ch ^ "\000" ^ Int.toString (#seqId res) ^ "\000" ^ #iCode res
                in accRev := (key, p) :: !accRev
                end
            | NONE => ()) (#residues ch)) (#chains m);
      List.rev (!accRev)
    end

  fun transformModel (xform : Geom3d.mat4, m : model) : model = {
    id = #id m,
    chains = Vector.map (fn ch =>
      {
        id = #id ch,
        residues = Vector.map (fn res =>
          {
            name = #name res,
            seqId = #seqId res,
            iCode = #iCode res,
            isHet = #isHet res,
            secStruct = #secStruct res,
            atoms = Vector.map (fn at =>
              {
                serial = #serial at,
                name = #name at,
                altLoc = #altLoc at,
                atomicNum = #atomicNum at,
                element = #element at,
                pos = Geom3d.transformPoint4 (xform, #pos at),
                occupancy = #occupancy at,
                bFactor = #bFactor at,
                charge = #charge at,
                isHet = #isHet at
              }) (#atoms res)
          }) (#residues ch)
      }) (#chains m)
  }

  fun superposeCa {mobile : model, target : model}
      : {rmsd : real, aligned : model, rotation : Geom3d.mat4, translation : Geom3d.vec3} =
    let
      val mobCas = collectCaByKey mobile
      val tgtCas = collectCaByKey target
      val tgtMap =
        List.foldl (fn ((k, p), mp) => StringMap.insert (mp, k, p)) StringMap.empty tgtCas
      val keyMatched =
        List.mapPartial (fn (k, mp) =>
          case StringMap.find (tgtMap, k) of
            SOME tp => SOME (mp, tp)
          | NONE => NONE) mobCas
      val paired =
        if not (List.null keyMatched) then keyMatched
        else if List.length mobCas > 0 andalso List.length mobCas = List.length tgtCas then
          ListPair.map (fn ((_, mp), (_, tp)) => (mp, tp)) (mobCas, tgtCas)
        else []
    in
      if List.null paired then
        if List.null mobCas andalso List.null tgtCas then
          {
            rmsd = 0.0,
            aligned = mobile,
            rotation = Geom3d.identity4,
            translation = Geom3d.zeroVec3
          }
        else
          ChemError.fail (ChemError.Format, "BIO-NO-CA-MATCH",
            "no matched C-alpha atoms found between mobile and target models")
      else
        let
          val mobVec = Vector.fromList (List.map #1 paired)
          val tgtVec = Vector.fromList (List.map #2 paired)
          val {rotation, translation, rmsd, ...} = Geom3d.kabschAlign (mobVec, tgtVec)
          val xform =
            Geom3d.mul4 (
              Geom3d.translate4 (#dx translation, #dy translation, #dz translation),
              rotation)
        in
          {
            rmsd = rmsd,
            aligned = transformModel (xform, mobile),
            rotation = rotation,
            translation = translation
          }
        end
    end

  (* ---- Ligand Extraction to Sanitized ChemMol.t ---- *)

  fun parsePdbCharge (s : string) : int =
    let val t = trim s
    in
      if t = "" then 0
      else if t = "+" then 1
      else if t = "-" then ~1
      else
        let
          val n = String.size t
          fun allDigits (str : string) : bool =
            let
              val m = String.size str
              fun lp i =
                if i >= m then m > 0
                else
                  let val c = String.sub (str, i)
                  in c >= #"0" andalso c <= #"9" andalso lp (i + 1)
                  end
            in
              lp 0
            end
        in
          if n >= 2 andalso (String.sub (t, n - 1) = #"+" orelse String.sub (t, n - 1) = #"-") then
            let
              val prefix = String.substring (t, 0, n - 1)
            in
              if allDigits prefix then
                let val mag = parseIntStrict (prefix, "PDB formal charge")
                in if String.sub (t, n - 1) = #"-" then ~mag else mag
                end
              else ChemError.fail (ChemError.Format, "BIO-CHARGE",
                "invalid PDB formal charge '" ^ t ^ "'")
            end
          else parseIntStrict (t, "PDB formal charge")
        end
    end

  fun extractLigand {chainId : string, seqId : int, resName : string option}
                    (st : structure_bio) : ChemMol.t =
    if Vector.length (#models st) = 0 then
      ChemError.fail (ChemError.Format, "BIO-LIGAND-NO-MODEL",
        "structure contains no coordinate models")
    else
      let
        val m0 = Vector.sub (#models st, 0)
        val chOpt =
          Vector.find (fn ch => #id ch = chainId) (#chains m0)
        val resOpt =
          case chOpt of
            NONE => NONE
          | SOME ch =>
              Vector.find (fn res =>
                #seqId res = seqId andalso
                (case resName of
                   NONE => true
                 | SOME rn => toUpperAscii (trim (#name res)) = toUpperAscii (trim rn)))
                (#residues ch)
        val res =
          case resOpt of
            SOME r => r
          | NONE =>
              ChemError.fail (ChemError.Format, "BIO-LIGAND-NOT-FOUND",
                "ligand residue not found in chain '" ^ chainId ^ "' seqId " ^ Int.toString seqId)

        (* Filter duplicate alternate conformations keeping "" or "A" or first seen per atom name *)
        val chosenByName : bio_atom StringMap.map ref = ref StringMap.empty
        val keptRev = ref ([] : bio_atom list)
        val () =
          Vector.app (fn at =>
            let val nm = trim (#name at)
            in
              if nm = "" then keptRev := at :: !keptRev
              else
                case StringMap.find (!chosenByName, nm) of
                  NONE =>
                    (chosenByName := StringMap.insert (!chosenByName, nm, at);
                     keptRev := at :: !keptRev)
                | SOME prev =>
                    if (#altLoc prev <> "" andalso #altLoc prev <> "A")
                       andalso (#altLoc at = "" orelse #altLoc at = "A")
                    then chosenByName := StringMap.insert (!chosenByName, nm, at)
                    else ()
            end) (#atoms res)

        (* Preserve original order of kept atoms *)
        val keptAtoms =
          let
            val seen = ref StringMap.empty
            val outRev = ref []
          in
            Vector.app (fn at =>
              let val nm = trim (#name at)
              in
                if nm = "" then outRev := at :: !outRev
                else if StringMap.member (!seen, nm) then ()
                else
                  case StringMap.find (!chosenByName, nm) of
                    SOME chosen =>
                      (seen := StringMap.insert (!seen, nm, ());
                       outRev := chosen :: !outRev)
                  | NONE => ()
              end) (#atoms res);
            List.rev (!outRev)
          end

        val bld = ChemMol.Builder.new ()
        val () = ChemMol.Builder.setTitle (bld, #name res)
        val serialToDense : int IntMap.map ref = ref IntMap.empty
        val coordsRev = ref ([] : Geom3d.point3 list)

        val () =
          List.app (fn at =>
            let
              val zNum =
                if #atomicNum at > 0 andalso #atomicNum at <= ChemElement.maxAtomicNum then
                  #atomicNum at
                else
                  case ChemElement.bySymbol (#element at) of
                    SOME el => #atomicNum el
                  | NONE =>
                      ChemError.fail (ChemError.Valence, "BIO-LIGAND-ELEM",
                        "cannot determine element for ligand atom '" ^ #name at ^ "'")
              val chg = parsePdbCharge (#charge at)
              val denseId = ChemMol.Builder.addAtom (bld, {
                atomicNum = zNum,
                formalCharge = chg,
                isotope = NONE,
                explicitH = 0,
                implicitH = 0,
                radicals = 0,
                aromatic = false,
                hybridization = ChemMol.HybUnspecified,
                stereo = ChemMol.AtomStereoNone,
                cip = NONE,
                atomMap = NONE,
                props = [("pdb_atom_name", #name at)]
              })
            in
              serialToDense := IntMap.insert (!serialToDense, #serial at, denseId);
              coordsRev := #pos at :: !coordsRev
            end) keptAtoms

        val () =
          if not (List.null keptAtoms) then
            ChemMol.Builder.setConformer (bld, {
              id = 0,
              is3d = true,
              coords = Vector.fromList (List.rev (!coordsRev))
            })
          else ()

        val conectBondsAdded = ref 0
        val seenBonds : unit StringMap.map ref = ref StringMap.empty
        val () =
          List.app (fn (s1, s2) =>
            case (IntMap.find (!serialToDense, s1), IntMap.find (!serialToDense, s2)) of
              (SOME d1, SOME d2) =>
                if d1 <> d2 then
                  let
                    val u = Int.min (d1, d2)
                    val v = Int.max (d1, d2)
                    val bKey = Int.toString u ^ ":" ^ Int.toString v
                  in
                    if StringMap.member (!seenBonds, bKey) then ()
                    else
                      (seenBonds := StringMap.insert (!seenBonds, bKey, ());
                       ignore (ChemMol.Builder.addBond (bld, {
                         src = u,
                         dst = v,
                         order = ChemMol.Single,
                         aromatic = false,
                         conjugated = false,
                         stereo = ChemMol.BondStereoNone,
                         cip = NONE,
                         dir = ChemMol.DirNone,
                         stereoAtoms = NONE
                       }));
                       conectBondsAdded := !conectBondsAdded + 1)
                  end
                else ()
            | _ => ()) (#conect st)

        val molRaw = ChemMol.Builder.freeze bld
        val molWithBonds =
          if !conectBondsAdded = 0 andalso ChemMol.atomCount molRaw > 1 then
            ChemMolFile.perceiveBonds ChemLimits.defaults molRaw
          else molRaw
      in
        ChemPerceive.sanitize ChemPerceive.defaultOptions molWithBonds
      end
end
