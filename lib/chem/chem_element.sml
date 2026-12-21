(* IUPAC periodic table, isotopes, and isotopic envelope calculations.

   Implements: CHEM_ELEMENT *)
structure ChemElement :> CHEM_ELEMENT =
struct
  type isotope = {
    massNumber : int,
    mass : real,
    abundance : real
  }

  type element = {
    atomicNum : int,
    symbol : string,
    name : string,
    atomicWeight : real,
    exactMass : real,
    covalentRadius : real,
    vdwRadius : real,
    electronegativity : real option,
    defaultValences : int list,
    cpkRgb : Word8.word * Word8.word * Word8.word,
    group : int option,
    period : int,
    isotopes : isotope list
  }

  type formula_counts = (int * int) list

  val maxAtomicNum = 118

  fun convertRaw (r : ChemElementData.raw_element) : element =
    {
      atomicNum = #atomicNum r,
      symbol = #symbol r,
      name = #name r,
      atomicWeight = #atomicWeight r,
      exactMass = #exactMass r,
      covalentRadius = #covalentRadius r,
      vdwRadius = #vdwRadius r,
      electronegativity = #electronegativity r,
      defaultValences = #defaultValences r,
      cpkRgb = #cpkRgb r,
      group = #group r,
      period = #period r,
      isotopes = List.map (fn (a, m, p) => {massNumber = a, mass = m, abundance = p}) (#isotopes r)
    }

  val table : element vector = Vector.map convertRaw ChemElementData.elements

  fun trimLower (s : string) : string =
    let
      val ss = Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s))
    in
      String.map Char.toLower (Substring.string ss)
    end

  val symMap : int StringMap.map =
    Vector.foldl (fn (e, m) => StringMap.insert (m, trimLower (#symbol e), #atomicNum e))
      StringMap.empty table

  val nameMap : int StringMap.map =
    let
      val m0 = Vector.foldl (fn (e, m) => StringMap.insert (m, trimLower (#name e), #atomicNum e))
        StringMap.empty table
      val m1 = StringMap.insert (m0, "aluminum", 13)
      val m2 = StringMap.insert (m1, "sulphur", 16)
      val m3 = StringMap.insert (m2, "cesium", 55)
    in
      m3
    end

  fun byAtomicNum (z : int) : element option =
    if z >= 0 andalso z <= maxAtomicNum then SOME (Vector.sub (table, z))
    else NONE

  fun bySymbol (sym : string) : element option =
    case StringMap.find (symMap, trimLower sym) of
      SOME z => SOME (Vector.sub (table, z))
    | NONE => NONE

  fun byName (name : string) : element option =
    case StringMap.find (nameMap, trimLower name) of
      SOME z => SOME (Vector.sub (table, z))
    | NONE => NONE

  fun get (z : int) : element =
    if z >= 0 andalso z <= maxAtomicNum then Vector.sub (table, z)
    else ChemError.fail (ChemError.Valence, "ELEM-RANGE",
      "invalid atomic number " ^ Int.toString z)

  fun symbol z = #symbol (get z)
  fun atomicWeight z = #atomicWeight (get z)
  fun monoisotopicMass z = #exactMass (get z)
  fun covalentRadius z = #covalentRadius (get z)
  fun vdwRadius z = #vdwRadius (get z)
  fun electronegativity z = #electronegativity (get z)
  fun defaultValences z = #defaultValences (get z)
  fun cpkColor z = #cpkRgb (get z)

  fun isotopeMass (z : int, massNum : int) : real option =
    case byAtomicNum z of
      NONE => NONE
    | SOME elem =>
        Option.map #mass (List.find (fn iso => #massNumber iso = massNum) (#isotopes elem))

  fun allElements () : element list =
    List.tabulate (Vector.length table, fn i => Vector.sub (table, i))

  fun normalizeCounts (counts : formula_counts) : (int * int) list =
    let
      fun add ((z, c), acc) =
        let
          val _ = get z
        in
          if c < 0 then
            ChemError.fail (ChemError.Valence, "FORMULA-NEG",
              "negative element count for Z=" ^ Int.toString z)
          else if c = 0 then acc
          else
            let
              val prev = case IntMap.find (acc, z) of SOME k => k | NONE => 0
            in
              IntMap.insert (acc, z, prev + c)
            end
        end
      val mp = List.foldl add IntMap.empty counts
    in
      IntMap.toList mp
    end

  fun hillFormula (counts : formula_counts) : string =
    let
      val norm = normalizeCounts counts
      val hasC = List.exists (fn (z, _) => z = 6) norm
      fun fmtTerm (z, c) =
        let val s = symbol z
        in if c = 1 then s else s ^ Int.toString c
        end
    in
      if hasC then
        let
          val (cList, rest1) = List.partition (fn (z, _) => z = 6) norm
          val (hList, rest2) = List.partition (fn (z, _) => z = 1) rest1
          val (dummyList, others) = List.partition (fn (z, _) => z = 0) rest2
          val sortedOthers = ListSort.sort (fn ((z1, _), (z2, _)) =>
            String.compare (symbol z1, symbol z2)) others
        in
          String.concat (List.map fmtTerm (cList @ hList @ sortedOthers @ dummyList))
        end
      else
        let
          val (dummyList, others) = List.partition (fn (z, _) => z = 0) norm
          val sortedOthers = ListSort.sort (fn ((z1, _), (z2, _)) =>
            String.compare (symbol z1, symbol z2)) others
        in
          String.concat (List.map fmtTerm (sortedOthers @ dummyList))
        end
    end

  fun exactMass (counts : formula_counts) : real =
    let
      val norm = normalizeCounts counts
    in
      List.foldl (fn ((z, c), acc) => acc + Real.fromInt c * monoisotopicMass z) 0.0 norm
    end

  fun averageMass (counts : formula_counts) : real =
    let
      val norm = normalizeCounts counts
    in
      List.foldl (fn ((z, c), acc) => acc + Real.fromInt c * atomicWeight z) 0.0 norm
    end

  fun isotopicEnvelope {threshold : real, resolution : real} (counts : formula_counts)
      : (real * real) list =
    let
      val () =
        if not (Real.isFinite threshold) orelse threshold < 0.0 then
          ChemError.fail (ChemError.Format, "ISO-THRESH", "invalid isotopic threshold")
        else if not (Real.isFinite resolution) orelse resolution < 0.0 then
          ChemError.fail (ChemError.Format, "ISO-RES", "invalid isotopic resolution")
        else ()
      val norm = normalizeCounts counts
      val effRes = Real.max (1.0e~7, resolution)
      val pruneCut = if threshold > 0.0 then threshold * 1.0e~4 else 0.0

      fun mergePeaks (peaks : (real * real) list) : (real * real) list =
        let
          val sorted = ListSort.sort (fn ((m1, _), (m2, _)) => Real.compare (m1, m2)) peaks
          fun loop ([], acc) = List.rev acc
            | loop ((m, p) :: rest, []) =
                if p <= 0.0 orelse p < pruneCut then loop (rest, [])
                else loop (rest, [(m, p)])
            | loop ((m, p) :: rest, (am, ap) :: accRest) =
                if p <= 0.0 orelse p < pruneCut then loop (rest, (am, ap) :: accRest)
                else if Real.abs (m - am) <= effRes then
                  let
                    val pSum = ap + p
                    val mAvg = (am * ap + m * p) / pSum
                  in
                    loop (rest, (mAvg, pSum) :: accRest)
                  end
                else
                  loop (rest, (m, p) :: (am, ap) :: accRest)
        in
          loop (sorted, [])
        end

      fun polyMul (a : (real * real) list, b : (real * real) list) : (real * real) list =
        let
          val raw =
            List.foldl (fn ((ma, pa), acc1) =>
              List.foldl (fn ((mb, pb), acc2) =>
                let val p = pa * pb
                in if p < pruneCut then acc2 else (ma + mb, p) :: acc2
                end) acc1 b) [] a
        in
          mergePeaks raw
        end

      fun polyPow (base : (real * real) list, n : int) : (real * real) list =
        let
          fun loop (b, k, acc) =
            if k <= 0 then acc
            else
              let
                val acc' = if k mod 2 = 1 then polyMul (acc, b) else acc
                val k' = k div 2
              in
                if k' = 0 then acc'
                else loop (polyMul (b, b), k', acc')
              end
        in
          loop (base, n, [(0.0, 1.0)])
        end

      fun elementDist (z : int) : (real * real) list =
        let
          val elem = get z
          val nat = List.filter (fn iso => #abundance iso > 0.0) (#isotopes elem)
        in
          case nat of
            [] => [(#exactMass elem, 1.0)]
          | _ =>
              let
                val raw = List.map (fn iso => (#mass iso, #abundance iso)) nat
              in
                mergePeaks raw
              end
        end
    in
      if List.null norm then []
      else
        let
          val full =
            List.foldl (fn ((z, c), acc) =>
              if z = 0 then acc
              else polyMul (acc, polyPow (elementDist z, c))) [(0.0, 1.0)] norm
          val filtered =
            if threshold > 0.0 then List.filter (fn (_, p) => p >= threshold) full
            else List.filter (fn (_, p) => p > 0.0) full
        in
          ListSort.sort (fn ((m1, _), (m2, _)) => Real.compare (m1, m2)) filtered
        end
    end
end
