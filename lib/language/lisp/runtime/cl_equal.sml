(* ANSI Common Lisp equality predicates (`EQ`, `EQL`, `EQUAL`, `EQUALP`) and
   GC-safe hashing (`cl_equal_sig.sml`).

   Implements: CL_EQUAL *)
structure ClEqual :> CL_EQUAL =
struct
  structure V = ClVal
  structure N = ClNum

  val fastStepBudget = 8192
  val hashMask : word = 0wx0FFFFFFF

  fun eqlFloat (x : real, y : real) : bool =
    Real.== (x, y) andalso Real.signBit x = Real.signBit y

  fun eqlRealPart (a : V.cl_real, b : V.cl_real) : bool =
    case (a, b) of
      (V.Fix x, V.Fix y) => x = y
    | (V.Big x, V.Big y) => IntInf.compare (x, y) = EQUAL
    | (V.Ratio x, V.Ratio y) => x = y
    | (V.SingleFloat x, V.SingleFloat y) => eqlFloat (x, y)
    | (V.DoubleFloat x, V.DoubleFloat y) => eqlFloat (x, y)
    | _ => false

  fun eq (a : V.cl_val, b : V.cl_val) : bool =
    if Runtime.same (a, b) then true
    else
      case (a, b) of
        (V.Nil, V.Nil) => true
      | (V.Unbound, V.Unbound) => true
      | (V.Fixnum x, V.Fixnum y) => x = y
      | (V.Bignum x, V.Bignum y) => IntInf.compare (x, y) = EQUAL
      | (V.Rat x, V.Rat y) => x = y
      | (V.SFloat x, V.SFloat y) => eqlFloat (x, y)
      | (V.DFloat x, V.DFloat y) => eqlFloat (x, y)
      | (V.Complex (r1, i1), V.Complex (r2, i2)) => eqlRealPart (r1, r2) andalso eqlRealPart (i1, i2)
      | (V.Char x, V.Char y) => x = y
      | (V.Sym c1, V.Sym c2) => ClSym.equal (ClSym.cellSym c1, ClSym.cellSym c2)
      | (V.Pkg p1, V.Pkg p2) => ClPackage.packageEqual (p1, p2)
      | (V.Cons (r1, _), V.Cons (r2, _)) => r1 = r2
      | (V.Arr (V.ClArray a1), V.Arr (V.ClArray a2)) => #id a1 = #id a2
      | (V.Clos (V.ClClosInstance c1), V.Clos (V.ClClosInstance c2)) => #id c1 = #id c2
      | (V.HashTab (V.ClHashTab h1), V.HashTab (V.ClHashTab h2)) => #id h1 = #id h2
      | (V.Pathname (V.ClPathname p1), V.Pathname (V.ClPathname p2)) => #id p1 = #id p2
      | (V.RandomState r1, V.RandomState r2) => r1 = r2
      | (V.Readtable (V.ClReadtable r1), V.Readtable (V.ClReadtable r2)) => #id r1 = #id r2
      | (V.Restart (V.ClRestart r1), V.Restart (V.ClRestart r2)) => #id r1 = #id r2
      | (V.Stream (V.ClStream s1), V.Stream (V.ClStream s2)) => #id s1 = #id s2
      | (V.Struct (V.ClStruct s1), V.Struct (V.ClStruct s2)) => #id s1 = #id s2
      | (V.Fun f1, V.Fun f2) => Runtime.same (f1, f2)
      | _ => false

  fun eql (a : V.cl_val, b : V.cl_val) : bool =
    if eq (a, b) then true
    else
      case (a, b) of
        (V.Bignum x, V.Bignum y) => IntInf.compare (x, y) = EQUAL
      | (V.Rat x, V.Rat y) => x = y
      | (V.SFloat x, V.SFloat y) => eqlFloat (x, y)
      | (V.DFloat x, V.DFloat y) => eqlFloat (x, y)
      | (V.Complex (r1, i1), V.Complex (r2, i2)) => eqlRealPart (r1, r2) andalso eqlRealPart (i1, i2)
      | _ => false

  fun arrActiveLen (V.ClArray a : V.cl_array) : int =
    case !(#fillPtr a) of
      SOME fp => fp
    | NONE => !(#totalSize a)

  fun arrRawReadChar (V.ClArray a : V.cl_array, idx : int) : int =
    case !(#displacedTo a) of
      SOME t => arrRawReadChar (t, !(#displacedOffset a) + idx)
    | NONE =>
        (case !(#data a) of
           V.DataChar arr => Array.sub (arr, idx)
         | _ => 0)

  fun arrRawReadBit (V.ClArray a : V.cl_array, idx : int) : int =
    case !(#displacedTo a) of
      SOME t => arrRawReadBit (t, !(#displacedOffset a) + idx)
    | NONE =>
        (case !(#data a) of
           V.DataBit arr =>
             let
               val byte = Word8Array.sub (arr, idx div 8)
               val bit = Word8.andb (Word8.>> (byte, Word.fromInt (idx mod 8)), 0w1)
             in
               Word8.toInt bit
             end
         | _ => 0)

  fun arrRawReadBoxed (V.ClArray a : V.cl_array, idx : int) : V.cl_val =
    case !(#displacedTo a) of
      SOME t => arrRawReadBoxed (t, !(#displacedOffset a) + idx)
    | NONE =>
        (case !(#data a) of
           V.DataNil _ => V.Nil
         | V.DataBit _ => V.Fixnum (arrRawReadBit (V.ClArray a, idx))
         | V.DataU8 arr => V.Fixnum (Word8.toInt (Word8Array.sub (arr, idx)))
         | V.DataChar arr => V.Char (Array.sub (arr, idx))
         | V.DataDFloat arr => V.DFloat (RealArray.sub (arr, idx))
         | V.DataT arr => Array.sub (arr, idx))

  fun isSimpleRank1 (V.ClArray a : V.cl_array) : bool =
    List.length (!(#dims a)) = 1

  fun strEq (a1 : V.cl_array, a2 : V.cl_array) : bool =
    let
      val n = arrActiveLen a1
    in
      n = arrActiveLen a2 andalso
      let
        fun lp i =
          i >= n orelse (arrRawReadChar (a1, i) = arrRawReadChar (a2, i) andalso lp (i + 1))
      in
        lp 0
      end
    end

  fun bitVecEq (a1 : V.cl_array, a2 : V.cl_array) : bool =
    let
      val n = arrActiveLen a1
    in
      n = arrActiveLen a2 andalso
      let
        fun lp i =
          i >= n orelse (arrRawReadBit (a1, i) = arrRawReadBit (a2, i) andalso lp (i + 1))
      in
        lp 0
      end
    end

  fun pathCompEq (V.PathUnspec, V.PathUnspec) = true
    | pathCompEq (V.PathNil, V.PathNil) = true
    | pathCompEq (V.PathWild, V.PathWild) = true
    | pathCompEq (V.PathExact a, V.PathExact b) = a = b
    | pathCompEq (V.PathWildStr a, V.PathWildStr b) = #prefix a = #prefix b andalso #suffix a = #suffix b
    | pathCompEq _ = false

  fun pathnameEq (V.ClPathname p1, V.ClPathname p2) : bool =
    #logical p1 = #logical p2
    andalso #host p1 = #host p2
    andalso #device p1 = #device p2
    andalso #directory p1 = #directory p2
    andalso pathCompEq (#name p1, #name p2)
    andalso pathCompEq (#ptype p1, #ptype p2)
    andalso #version p1 = #version p2

  fun newPairSet () : (int * int) -> bool =
    let
      val buckets = ref (Array.array (64, [] : (int * int) list))
      val count = ref 0
      fun hashPair (id1 : int, id2 : int) : word =
        Word.xorb (Word.* (Word.fromInt id1, 0w2654435761),
                   Word.* (Word.fromInt id2, 0w2246822519))
      fun rehash () =
        let
          val old = !buckets
          val newCap = Array.length old * 2
          val nw = Array.array (newCap, [] : (int * int) list)
          val mask = Word.fromInt (newCap - 1)
          fun insOld i =
            if i >= Array.length old then ()
            else (
              List.app (fn (p as (a, b)) =>
                let val idx = Word.toInt (Word.andb (hashPair (a, b), mask)) in
                  Array.update (nw, idx, p :: Array.sub (nw, idx))
                end) (Array.sub (old, i));
              insOld (i + 1)
            )
        in
          insOld 0;
          buckets := nw
        end
      fun seenOrInsert (id1 : int, id2 : int) : bool =
        let
          val arr = !buckets
          val cap = Array.length arr
          val idx = Word.toInt (Word.andb (hashPair (id1, id2), Word.fromInt (cap - 1)))
          val b = Array.sub (arr, idx)
          fun exists [] = false
            | exists ((x, y) :: r) = (x = id1 andalso y = id2) orelse exists r
        in
          if exists b then true
          else (
            Array.update (arr, idx, (id1, id2) :: b);
            count := !count + 1;
            if !count * 4 >= cap * 3 then rehash () else ();
            false
          )
        end
    in
      seenOrInsert
    end

  fun fastEqual (a : V.cl_val, b : V.cl_val, budget : int ref) : bool option =
    if eql (a, b) then SOME true
    else
      case (a, b) of
        (V.Cons (ca1, cd1), V.Cons (ca2, cd2)) =>
          if !budget <= 0 then NONE
          else (
            budget := !budget - 1;
            case fastEqual (!ca1, !ca2, budget) of
              SOME true => fastEqual (!cd1, !cd2, budget)
            | res => res
          )
      | (V.Arr (a1 as V.ClArray r1), V.Arr (a2 as V.ClArray r2)) =>
          (case (#elemType r1, #elemType r2) of
             (V.ElemChar, V.ElemChar) =>
               if isSimpleRank1 a1 andalso isSimpleRank1 a2 then SOME (strEq (a1, a2)) else SOME false
           | (V.ElemChar, V.ElemNil) =>
               SOME (isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso arrActiveLen a1 = 0 andalso arrActiveLen a2 = 0)
           | (V.ElemNil, V.ElemChar) =>
               SOME (isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso arrActiveLen a1 = 0 andalso arrActiveLen a2 = 0)
           | (V.ElemNil, V.ElemNil) =>
               SOME (isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso arrActiveLen a1 = arrActiveLen a2)
           | (V.ElemBit, V.ElemBit) =>
               if isSimpleRank1 a1 andalso isSimpleRank1 a2 then SOME (bitVecEq (a1, a2)) else SOME false
           | _ => SOME false)
      | (V.Pathname p1, V.Pathname p2) => SOME (pathnameEq (p1, p2))
      | (V.HashTab _, V.HashTab _) => NONE
      | _ => SOME false

  fun slowEqual (a0 : V.cl_val, b0 : V.cl_val) : bool =
    let
      val seenOrInsert = newPairSet ()
      fun work [] = true
        | work ((a, b) :: rest) =
            if eql (a, b) then work rest
            else
              case (a, b) of
                (V.Cons (ca1, cd1), V.Cons (ca2, cd2)) =>
                  if seenOrInsert (V.objId a, V.objId b) then work rest
                  else work ((!ca1, !ca2) :: (!cd1, !cd2) :: rest)
              | (V.Arr (a1 as V.ClArray r1), V.Arr (a2 as V.ClArray r2)) =>
                  (case (#elemType r1, #elemType r2) of
                     (V.ElemChar, V.ElemChar) =>
                       isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso strEq (a1, a2) andalso work rest
                   | (V.ElemChar, V.ElemNil) =>
                       isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso arrActiveLen a1 = 0 andalso arrActiveLen a2 = 0 andalso work rest
                   | (V.ElemNil, V.ElemChar) =>
                       isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso arrActiveLen a1 = 0 andalso arrActiveLen a2 = 0 andalso work rest
                   | (V.ElemNil, V.ElemNil) =>
                       isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso arrActiveLen a1 = arrActiveLen a2 andalso work rest
                   | (V.ElemBit, V.ElemBit) =>
                       isSimpleRank1 a1 andalso isSimpleRank1 a2 andalso bitVecEq (a1, a2) andalso work rest
                   | _ => false)
              | (V.Pathname p1, V.Pathname p2) =>
                  pathnameEq (p1, p2) andalso work rest
              | _ => false
    in
      work [(a0, b0)]
    end

  fun equal (a : V.cl_val, b : V.cl_val) : bool =
    case fastEqual (a, b, ref fastStepBudget) of
      SOME res => res
    | NONE => slowEqual (a, b)

  fun activeDims (V.ClArray a : V.cl_array) : int list =
    case !(#fillPtr a) of
      SOME fp => [fp]
    | NONE => !(#dims a)

  fun fastEqualp (a : V.cl_val, b : V.cl_val, budget : int ref) : bool option =
    if eql (a, b) then SOME true
    else if N.isNumber a andalso N.isNumber b then
      SOME (case N.numEq [a, b] of N.NumOk res => res | N.NumErr _ => false)
    else
      case (a, b) of
        (V.Char c1, V.Char c2) =>
          SOME (CaseFold.foldCodePoint c1 = CaseFold.foldCodePoint c2)
      | (V.Cons (ca1, cd1), V.Cons (ca2, cd2)) =>
          if !budget <= 0 then NONE
          else (
            budget := !budget - 1;
            case fastEqualp (!ca1, !ca2, budget) of
              SOME true => fastEqualp (!cd1, !cd2, budget)
            | res => res
          )
      | (V.Arr a1, V.Arr a2) =>
          if activeDims a1 <> activeDims a2 then SOME false
          else if !budget <= 0 then NONE
          else (
            budget := !budget - 1;
            let
              val n = arrActiveLen a1
              fun lp i =
                if i >= n then SOME true
                else
                  case fastEqualp (arrRawReadBoxed (a1, i), arrRawReadBoxed (a2, i), budget) of
                    SOME true => lp (i + 1)
                  | res => res
            in
              lp 0
            end
          )
      | (V.Struct (V.ClStruct s1), V.Struct (V.ClStruct s2)) =>
          let
            val V.ClStructDesc d1 = #desc s1
            val V.ClStructDesc d2 = #desc s2
            val sl1 = #slots s1
            val sl2 = #slots s2
            val n = Array.length sl1
          in
            if #id d1 <> #id d2 orelse n <> Array.length sl2 then SOME false
            else if !budget <= 0 then NONE
            else (
              budget := !budget - 1;
              let
                fun lp i =
                  if i >= n then SOME true
                  else
                    case fastEqualp (Array.sub (sl1, i), Array.sub (sl2, i), budget) of
                      SOME true => lp (i + 1)
                    | res => res
              in
                lp 0
              end
            )
          end
      | (V.Pathname p1, V.Pathname p2) => SOME (pathnameEq (p1, p2))
      | (V.HashTab _, V.HashTab _) => NONE
      | _ => SOME false

  fun slowEqualp (a0 : V.cl_val, b0 : V.cl_val) : bool =
    let
      val seenOrInsert = newPairSet ()
      fun eqp (a : V.cl_val, b : V.cl_val) : bool =
        if eql (a, b) then true
        else if N.isNumber a andalso N.isNumber b then
          (case N.numEq [a, b] of
             N.NumOk res => res
           | N.NumErr _ => false)
        else
          case (a, b) of
            (V.Char c1, V.Char c2) =>
              CaseFold.foldCodePoint c1 = CaseFold.foldCodePoint c2
          | (V.Cons (ca1, cd1), V.Cons (ca2, cd2)) =>
              if seenOrInsert (V.objId a, V.objId b) then true
              else eqp (!ca1, !ca2) andalso eqp (!cd1, !cd2)
          | (V.Arr a1, V.Arr a2) =>
              let
                val d1 = activeDims a1
                val d2 = activeDims a2
              in
                d1 = d2 andalso
                (if seenOrInsert (V.objId a, V.objId b) then true
                 else
                   let
                     val n = arrActiveLen a1
                     fun lp i =
                       i >= n orelse (eqp (arrRawReadBoxed (a1, i), arrRawReadBoxed (a2, i)) andalso lp (i + 1))
                   in
                     lp 0
                   end)
              end
          | (V.Struct (V.ClStruct s1), V.Struct (V.ClStruct s2)) =>
              let
                val V.ClStructDesc d1 = #desc s1
                val V.ClStructDesc d2 = #desc s2
              in
                #id d1 = #id d2 andalso
                Array.length (#slots s1) = Array.length (#slots s2) andalso
                (if seenOrInsert (V.objId a, V.objId b) then true
                 else
                   let
                     val sl1 = #slots s1
                     val sl2 = #slots s2
                     val n = Array.length sl1
                     fun lp i =
                       i >= n orelse (eqp (Array.sub (sl1, i), Array.sub (sl2, i)) andalso lp (i + 1))
                   in
                     lp 0
                   end)
              end
          | (V.Pathname p1, V.Pathname p2) => pathnameEq (p1, p2)
          | (V.HashTab (V.ClHashTab h1), V.HashTab (V.ClHashTab h2)) =>
              #test h1 = #test h2 andalso
              !(#count h1) = !(#count h2) andalso
              (if seenOrInsert (V.objId a, V.objId b) then true
               else
                 let
                   fun keyMatch (k1, k2) =
                     case #test h1 of
                       V.HtEq => eq (k1, k2)
                     | V.HtEql => eql (k1, k2)
                     | V.HtEqual => equal (k1, k2)
                     | V.HtEqualp => eqp (k1, k2)
                   val b2 = !(#buckets h2)
                   val n2 = Array.length b2
                   fun findInH2 k1 =
                     let
                       fun scanBucket i =
                         if i >= n2 then NONE
                         else
                           let
                             fun scanList [] = scanBucket (i + 1)
                               | scanList ((k2, v2) :: rest) =
                                   if keyMatch (k1, k2) then SOME v2
                                   else scanList rest
                           in
                             scanList (Array.sub (b2, i))
                           end
                     in
                       scanBucket 0
                     end
                   val b1 = !(#buckets h1)
                   val n1 = Array.length b1
                   fun checkAll i =
                     if i >= n1 then true
                     else
                       let
                         fun checkList [] = checkAll (i + 1)
                           | checkList ((k1, v1) :: rest) =
                               (case findInH2 k1 of
                                  SOME v2 => eqp (v1, v2) andalso checkList rest
                                | NONE => false)
                       in
                         checkList (Array.sub (b1, i))
                       end
                 in
                   checkAll 0
                 end)
          | _ => false
    in
      eqp (a0, b0)
    end

  fun equalp (a0 : V.cl_val, b0 : V.cl_val) : bool =
    case fastEqualp (a0, b0, ref fastStepBudget) of
      SOME res => res
    | NONE => slowEqualp (a0, b0)

  (* ---- Hashing ---- *)

  fun mixW (h : word, x : word) : word =
    Word.andb (Word.+ (Word.* (h, 0w16777619), Word.xorb (x, Word.>> (x, 0w16))), hashMask)

  fun hashString (s : string) : word =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, mixW (acc, Word.fromInt (Char.ord (String.sub (s, i)))))
    in
      lp (0, 0w2166136261)
    end

  fun hashBytes (v : Word8Vector.vector) : word =
    Word8Vector.foldl (fn (b, acc) => mixW (acc, Word.fromInt (Word8.toInt b))) 0w2166136261 v

  fun hashIntInf (z : IntInf.int) : word =
    Word.andb (Word.fromLargeInt (IntInf.andb (z, IntInf.fromInt 0x3FFFFFFF)), hashMask)

  fun hashFloat (r : real) : word =
    if Real.== (r, 0.0) then 0w0
    else
      hashBytes (BinaryFloat.encodeF64 (Binary.LittleEndian, r))

  fun hashRealPart (rn : V.cl_real) : word =
    case rn of
      V.Fix n => Word.andb (Word.fromInt n, hashMask)
    | V.Big z => hashIntInf z
    | V.Ratio q => mixW (hashIntInf (Rational.num q), hashIntInf (Rational.den q))
    | V.SingleFloat f => hashFloat f
    | V.DoubleFloat f => hashFloat f

  fun hashPathComp (V.PathUnspec) = 0w1
    | hashPathComp (V.PathNil) = 0w2
    | hashPathComp (V.PathWild) = 0w3
    | hashPathComp (V.PathExact s) = mixW (0w4, hashString s)
    | hashPathComp (V.PathWildStr {prefix, suffix}) = mixW (hashString prefix, hashString suffix)

  fun hashDirItem (V.DirLit s) = mixW (0w11, hashString s)
    | hashDirItem (V.DirWild) = 0w12
    | hashDirItem (V.DirWildInferiors) = 0w13
    | hashDirItem (V.DirUp) = 0w14
    | hashDirItem (V.DirBack) = 0w15

  fun hashPathname (V.ClPathname p : V.cl_pathname) : word =
    let
      val h0 = if #logical p then 0w101 else 0w103
      val h1 = case #host p of NONE => h0 | SOME s => mixW (h0, hashString s)
      val h2 = case #device p of NONE => h1 | SOME s => mixW (h1, hashString s)
      val h3 =
        case #directory p of
          V.DirUnspec => mixW (h2, 0w7)
        | V.DirAbs items => List.foldl (fn (it, a) => mixW (a, hashDirItem it)) (mixW (h2, 0w8)) items
        | V.DirRel items => List.foldl (fn (it, a) => mixW (a, hashDirItem it)) (mixW (h2, 0w9)) items
      val h4 = mixW (mixW (h3, hashPathComp (#name p)), hashPathComp (#ptype p))
    in
      case #version p of
        V.VerUnspec => mixW (h4, 0w21)
      | V.VerNil => mixW (h4, 0w22)
      | V.VerNewest => mixW (h4, 0w23)
      | V.VerWild => mixW (h4, 0w24)
      | V.VerInt n => mixW (h4, Word.fromInt n)
    end

  fun eqlHashW (v : V.cl_val) : word =
    case v of
      V.Nil => 0w0
    | V.Unbound => 0w1
    | V.Fixnum n => Word.andb (Word.fromInt n, hashMask)
    | V.Bignum z => hashIntInf z
    | V.Rat q => mixW (hashIntInf (Rational.num q), hashIntInf (Rational.den q))
    | V.SFloat f => mixW (0w17, hashFloat f)
    | V.DFloat f => mixW (0w19, hashFloat f)
    | V.Complex (re, im) => mixW (hashRealPart re, hashRealPart im)
    | V.Char c => Word.andb (Word.* (Word.fromInt c, 0w2654435761), hashMask)
    | V.Sym c => mixW (0w31, Word.fromInt (ClSym.id (ClSym.cellSym c)))
    | _ => Word.andb (Word.fromInt (V.objId v), hashMask)

  fun eqlHash (v : V.cl_val) : int =
    Word.toInt (Word.andb (eqlHashW v, hashMask))

  fun sxhashW (v : V.cl_val, depth : int) : word =
    if depth <= 0 then 0w13
    else
      case v of
        V.Nil => 0w0
      | V.Sym c => mixW (0w31, hashString (ClSym.name (ClSym.cellSym c)))
      | V.Cons (ca, cd) =>
          mixW (sxhashW (!ca, depth - 1), sxhashW (!cd, depth - 1))
      | V.Arr (a as V.ClArray r) =>
          (case #elemType r of
             V.ElemNil =>
               if isSimpleRank1 a then Word.fromInt (arrActiveLen a)
               else Word.fromInt (V.objId v)
           | V.ElemChar =>
               if isSimpleRank1 a then
                 let
                   val n = arrActiveLen a
                   fun lp (i, acc) =
                     if i >= n orelse i >= 64 then acc
                     else lp (i + 1, mixW (acc, Word.fromInt (arrRawReadChar (a, i))))
                 in
                   lp (0, Word.fromInt n)
                 end
               else Word.fromInt (V.objId v)
           | V.ElemBit =>
               if isSimpleRank1 a then
                 let
                   val n = arrActiveLen a
                   fun lp (i, acc) =
                     if i >= n orelse i >= 64 then acc
                     else lp (i + 1, mixW (acc, Word.fromInt (arrRawReadBit (a, i))))
                 in
                   lp (0, Word.fromInt n)
                 end
               else Word.fromInt (V.objId v)
           | _ => Word.fromInt (V.objId v))
      | V.Pathname p => hashPathname p
      | V.HashTab (V.ClHashTab h) =>
          let
            val tTag =
              case #test h of
                V.HtEq => 0w101
              | V.HtEql => 0w102
              | V.HtEqual => 0w103
              | V.HtEqualp => 0w104
          in
            mixW (tTag, Word.fromInt (!(#count h)))
          end
      | _ => eqlHashW v

  fun sxhash (v : V.cl_val) : int =
    Word.toInt (Word.andb (sxhashW (v, 8), hashMask))

  fun hashNumericEqualp (v : V.cl_val) : word =
    case v of
      V.Fixnum n => hashFloat (Real.fromLargeInt (IntInf.fromInt n))
    | V.Bignum z => hashFloat (Rational.toReal (Rational.fromIntInf z))
    | V.Rat q => hashFloat (Rational.toReal q)
    | V.SFloat f => hashFloat (if Real.== (f, 0.0) then 0.0 else f)
    | V.DFloat f => hashFloat (if Real.== (f, 0.0) then 0.0 else f)
    | V.Complex (re, im) =>
        let
          val hr = hashNumericEqualp (V.realToVal re)
          val hi = hashNumericEqualp (V.realToVal im)
        in
          case N.zerop (V.realToVal im) of
            N.NumOk true => hr
          | _ => mixW (hr, hi)
        end
    | _ => 0w0

  fun equalpHashW (v : V.cl_val, depth : int) : word =
    if depth <= 0 then 0w17
    else if N.isNumber v then hashNumericEqualp v
    else
      case v of
        V.Char c => Word.fromInt (CaseFold.foldCodePoint c)
      | V.Cons (ca, cd) => mixW (equalpHashW (!ca, depth - 1), equalpHashW (!cd, depth - 1))
      | V.Arr a =>
          let
            val n = arrActiveLen a
            fun lp (i, acc) =
              if i >= n orelse i >= 32 then acc
              else lp (i + 1, mixW (acc, equalpHashW (arrRawReadBoxed (a, i), depth - 1)))
          in
            lp (0, Word.fromInt n)
          end
      | V.Struct (V.ClStruct s) =>
          let
            val V.ClStructDesc d = #desc s
            val sl = #slots s
            val n = Array.length sl
            fun lp (i, acc) =
              if i >= n orelse i >= 16 then acc
              else lp (i + 1, mixW (acc, equalpHashW (Array.sub (sl, i), depth - 1)))
          in
            lp (0, Word.fromInt (#id d))
          end
      | V.Pathname p => hashPathname p
      | V.HashTab (V.ClHashTab h) =>
          let
            val tTag =
              case #test h of
                V.HtEq => 0w101
              | V.HtEql => 0w102
              | V.HtEqual => 0w103
              | V.HtEqualp => 0w104
          in
            mixW (tTag, Word.fromInt (!(#count h)))
          end
      | _ => eqlHashW v

  fun equalpHash (v : V.cl_val) : int =
    Word.toInt (Word.andb (equalpHashW (v, 6), hashMask))
end
