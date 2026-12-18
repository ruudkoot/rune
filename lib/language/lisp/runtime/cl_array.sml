(* Specialized packed and general multi-dimensional Common Lisp arrays
   (`cl_array_sig.sml`).

   Implements: CL_ARRAY *)
structure ClArray :> CL_ARRAY =
struct
  structure V = ClVal
  structure C = ClControl

  datatype bit_target =
      BitFresh
    | BitInPlace
    | BitInto of V.cl_array

  fun failType (msg : string, datum : V.cl_val, expType : string) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", datum), ("EXPECTED-TYPE", V.internCl expType)]))

  fun failTypeVal (msg : string, datum : V.cl_val, expTypeVal : V.cl_val) : 'a =
    C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", datum), ("EXPECTED-TYPE", expTypeVal)]))

  fun fpExpectedType () : V.cl_val =
    V.smlToList [
      V.internCl "AND",
      V.internCl "VECTOR",
      V.smlToList [V.internCl "SATISFIES", V.internCl "ARRAY-HAS-FILL-POINTER-P"]
    ]

  fun bitArrayExpectedType () : V.cl_val =
    V.smlToList [V.internCl "ARRAY", V.internCl "BIT"]

  fun failErr (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("SIMPLE-ERROR", msg, []))

  fun productDims (dims : int list) : int =
    List.foldl (fn (d, acc) =>
      if d < 0 then failErr "Array dimension must be non-negative"
      else d * acc) 1 dims

  fun byteCountForBits (nBits : int) : int =
    (nBits + 7) div 8

  fun toBitInt (V.Fixnum 0) = 0
    | toBitInt (V.Fixnum 1) = 1
    | toBitInt v = failType ("Expected BIT (0 or 1)", v, "BIT")

  fun toU8Word (V.Fixnum n) =
        if n >= 0 andalso n <= 255 then Word8.fromInt n
        else failTypeVal ("Expected (UNSIGNED-BYTE 8)", V.Fixnum n, V.smlToList [V.internCl "UNSIGNED-BYTE", V.Fixnum 8])
    | toU8Word v = failTypeVal ("Expected (UNSIGNED-BYTE 8)", v, V.smlToList [V.internCl "UNSIGNED-BYTE", V.Fixnum 8])

  fun toCharCode (V.Char c) = c
    | toCharCode v = failType ("Expected CHARACTER", v, "CHARACTER")

  fun toDoubleReal (V.DFloat r) = r
    | toDoubleReal (V.SFloat r) = r
    | toDoubleReal (V.Fixnum n) = Real.fromInt n
    | toDoubleReal (V.Bignum z) = Rational.toReal (Rational.fromIntInf z)
    | toDoubleReal (V.Rat q) = Rational.toReal q
    | toDoubleReal v = failType ("Expected DOUBLE-FLOAT", v, "DOUBLE-FLOAT")

  fun readBitRaw (arr : Word8Array.array, idx : int) : int =
    let
      val b = Word8Array.sub (arr, idx div 8)
      val bit = Word8.andb (Word8.>> (b, Word.fromInt (idx mod 8)), 0w1)
    in
      Word8.toInt bit
    end

  fun writeBitRaw (arr : Word8Array.array, idx : int, bitVal : int) : unit =
    let
      val bi = idx div 8
      val sh = Word.fromInt (idx mod 8)
      val mask = Word8.<< (0w1, sh)
      val cur = Word8Array.sub (arr, bi)
      val next =
        if bitVal = 0 then Word8.andb (cur, Word8.notb mask)
        else Word8.orb (cur, mask)
    in
      Word8Array.update (arr, bi, next)
    end

  fun allocData (elemType : V.cl_array_elem_type, total : int, initOpt : V.cl_val option) : V.cl_array_data =
    case elemType of
      V.ElemNil =>
        (case initOpt of
           SOME v => failTypeVal ("Cannot supply :initial-element for (ARRAY NIL)", v, V.Nil)
         | NONE => V.DataNil total)
    | V.ElemBit =>
        let
          val fillBit = case initOpt of SOME v => toBitInt v | NONE => 0
          val fillByte : Word8.word = if fillBit = 0 then 0w0 else 0wxFF
        in
          V.DataBit (Word8Array.array (byteCountForBits total, fillByte))
        end
    | V.ElemU8 =>
        let
          val fillByte = case initOpt of SOME v => toU8Word v | NONE => 0w0
        in
          V.DataU8 (Word8Array.array (total, fillByte))
        end
    | V.ElemChar =>
        let
          val fillCp = case initOpt of SOME v => toCharCode v | NONE => Char.ord #" "
        in
          V.DataChar (Array.array (total, fillCp))
        end
    | V.ElemDFloat =>
        let
          val fillR = case initOpt of SOME v => toDoubleReal v | NONE => 0.0
        in
          V.DataDFloat (RealArray.array (total, fillR))
        end
    | V.ElemT =>
        let
          val fillV = case initOpt of SOME v => v | NONE => V.Nil
        in
          V.DataT (Array.array (total, fillV))
        end

  fun readDirect (d : V.cl_array_data, idx : int) : V.cl_val =
    case d of
      V.DataNil _ => failTypeVal ("Cannot access element of (ARRAY NIL)", V.Fixnum idx, V.Nil)
    | V.DataBit a => V.Fixnum (readBitRaw (a, idx))
    | V.DataU8 a => V.Fixnum (Word8.toInt (Word8Array.sub (a, idx)))
    | V.DataChar a => V.Char (Array.sub (a, idx))
    | V.DataDFloat a => V.DFloat (RealArray.sub (a, idx))
    | V.DataT a => Array.sub (a, idx)

  fun writeDirect (d : V.cl_array_data, idx : int, v : V.cl_val) : unit =
    case d of
      V.DataNil _ => failTypeVal ("Cannot store element in (ARRAY NIL)", v, V.Nil)
    | V.DataBit a => writeBitRaw (a, idx, toBitInt v)
    | V.DataU8 a => Word8Array.update (a, idx, toU8Word v)
    | V.DataChar a => Array.update (a, idx, toCharCode v)
    | V.DataDFloat a => RealArray.update (a, idx, toDoubleReal v)
    | V.DataT a => Array.update (a, idx, v)

  fun rowMajorAref (V.ClArray a : V.cl_array, idx : int) : V.cl_val =
    let val total = !(#totalSize a) in
      if idx < 0 orelse idx >= total then
        failErr ("Array row-major index " ^ Int.toString idx ^ " out of bounds [0, " ^ Int.toString total ^ ")")
      else
        case !(#displacedTo a) of
          SOME target => rowMajorAref (target, !(#displacedOffset a) + idx)
        | NONE => readDirect (!(#data a), idx)
    end

  fun rowMajorAset (V.ClArray a : V.cl_array, idx : int, v : V.cl_val) : V.cl_val =
    let val total = !(#totalSize a) in
      if idx < 0 orelse idx >= total then
        failErr ("Array row-major index " ^ Int.toString idx ^ " out of bounds [0, " ^ Int.toString total ^ ")")
      else (
        case !(#displacedTo a) of
          SOME target => ignore (rowMajorAset (target, !(#displacedOffset a) + idx, v))
        | NONE => writeDirect (!(#data a), idx, v);
        v
      )
    end

  fun seqItems (v : V.cl_val) : V.cl_val list =
    case v of
      V.Nil => []
    | V.Cons _ =>
        (case V.listToSml v of
           SOME xs => xs
         | NONE => failErr "Initial-contents list must be a proper list")
    | V.Arr (src as V.ClArray r) =>
        if List.length (!(#dims r)) <> 1 then
          failErr "Initial-contents sequence must have rank 1"
        else
          let
            val n =
              case !(#fillPtr r) of
                SOME fp => fp
              | NONE => !(#totalSize r)
            fun lp (i, acc) =
              if i < 0 then acc
              else lp (i - 1, rowMajorAref (src, i) :: acc)
          in
            lp (n - 1, [])
          end
    | _ => failErr "Invalid :initial-contents sequence"

  fun fillFromInitialContents (arr : V.cl_array, dims : int list, contents : V.cl_val) : unit =
    let
      val idxRef = ref 0
      fun walk ([], elem) =
            let val i = !idxRef in
              idxRef := i + 1;
              ignore (rowMajorAset (arr, i, elem))
            end
        | walk (d :: ds, seqVal) =
            let val items = seqItems seqVal in
              if List.length items <> d then
                failErr ("Initial-contents length mismatch: expected " ^ Int.toString d)
              else
                List.app (fn sub => walk (ds, sub)) items
            end
    in
      walk (dims, contents)
    end

  fun makeArray {dims, elemType, initialElement, initialContents, fillPtr, adjustable, displacedTo, displacedOffset} =
    let
      val total = productDims dims
      val () =
        case fillPtr of
          NONE => ()
        | SOME fp =>
            if List.length dims <> 1 then
              failErr "Only 1-dimensional arrays can have a fill-pointer"
            else if fp < 0 orelse fp > total then
              failErr ("Fill-pointer " ^ Int.toString fp ^ " out of bounds [0, " ^ Int.toString total ^ "]")
            else ()
      val data =
        case displacedTo of
          NONE => allocData (elemType, total, initialElement)
        | SOME (V.ClArray target) =>
            if #elemType target <> elemType then
              failErr "Displaced array element-type must match target array"
            else if displacedOffset < 0 orelse displacedOffset + total > !(#totalSize target) then
              failErr "Displaced array bounds exceed target array size"
            else
              allocData (elemType, 0, NONE)
      val arr = V.ClArray {
        id = V.freshObjId (),
        elemType = elemType,
        dims = ref dims,
        totalSize = ref total,
        data = ref data,
        fillPtr = ref fillPtr,
        adjustable = adjustable,
        displacedTo = ref displacedTo,
        displacedOffset = ref displacedOffset
      }
      val () =
        case initialContents of
          SOME c => fillFromInitialContents (arr, dims, c)
        | NONE => ()
    in
      arr
    end

  fun makeString (len : int, fillCp : int) : V.cl_array =
    if len < 0 then failErr "String length must be non-negative"
    else
      V.ClArray {
        id = V.freshObjId (),
        elemType = V.ElemChar,
        dims = ref [len],
        totalSize = ref len,
        data = ref (V.DataChar (Array.array (len, fillCp))),
        fillPtr = ref NONE,
        adjustable = false,
        displacedTo = ref NONE,
        displacedOffset = ref 0
      }

  fun stringFromUtf8 (s : string) : V.cl_array =
    let
      val arr = Array.fromList (Utf8.explode s)
      val n = Array.length arr
    in
      V.ClArray {
        id = V.freshObjId (),
        elemType = V.ElemChar,
        dims = ref [n],
        totalSize = ref n,
        data = ref (V.DataChar arr),
        fillPtr = ref NONE,
        adjustable = false,
        displacedTo = ref NONE,
        displacedOffset = ref 0
      }
    end

  fun stringToUtf8 (a : V.cl_array) : string = V.strToUtf8 a

  fun makeBitVector (bits : bool list) : V.cl_array =
    let
      val n = List.length bits
      val buf = Word8Array.array (byteCountForBits n, 0w0)
      fun fill (_, []) = ()
        | fill (i, b :: bs) =
            (if b then writeBitRaw (buf, i, 1) else ();
             fill (i + 1, bs))
      val () = fill (0, bits)
    in
      V.ClArray {
        id = V.freshObjId (),
        elemType = V.ElemBit,
        dims = ref [n],
        totalSize = ref n,
        data = ref (V.DataBit buf),
        fillPtr = ref NONE,
        adjustable = false,
        displacedTo = ref NONE,
        displacedOffset = ref 0
      }
    end

  fun makeVector (elems : V.cl_val list) : V.cl_array =
    let
      val arr = Array.fromList elems
      val n = Array.length arr
    in
      V.ClArray {
        id = V.freshObjId (),
        elemType = V.ElemT,
        dims = ref [n],
        totalSize = ref n,
        data = ref (V.DataT arr),
        fillPtr = ref NONE,
        adjustable = false,
        displacedTo = ref NONE,
        displacedOffset = ref 0
      }
    end

  fun isVector (V.ClArray a) : bool = List.length (!(#dims a)) = 1

  fun isSimpleArray (V.ClArray a) : bool =
    not (#adjustable a)
    andalso not (Option.isSome (!(#fillPtr a)))
    andalso not (Option.isSome (!(#displacedTo a)))

  fun isString (V.ClArray a) : bool =
    (#elemType a = V.ElemChar orelse #elemType a = V.ElemNil)
    andalso List.length (!(#dims a)) = 1

  fun isBitVector (V.ClArray a) : bool =
    #elemType a = V.ElemBit andalso List.length (!(#dims a)) = 1

  fun elemType (V.ClArray a) : V.cl_array_elem_type = #elemType a
  fun rank (V.ClArray a) : int = List.length (!(#dims a))
  fun dimensions (V.ClArray a) : int list = !(#dims a)

  fun dimension (V.ClArray a, axis : int) : int =
    let val ds = !(#dims a) in
      if axis < 0 orelse axis >= List.length ds then
        failErr ("array-dimension: invalid axis " ^ Int.toString axis)
      else List.nth (ds, axis)
    end

  fun totalSize (V.ClArray a) : int = !(#totalSize a)

  fun length (V.ClArray a) : int =
    case !(#dims a) of
      [_] =>
        (case !(#fillPtr a) of
           SOME fp => fp
         | NONE => !(#totalSize a))
    | _ => failType ("length: array is not a vector", V.Arr (V.ClArray a), "VECTOR")

  fun hasFillPointer (V.ClArray a) : bool = Option.isSome (!(#fillPtr a))

  fun fillPointer (V.ClArray a) : int =
    case !(#fillPtr a) of
      SOME fp => fp
    | NONE => failTypeVal ("fill-pointer: array has no fill pointer", V.Arr (V.ClArray a), fpExpectedType ())

  fun setFillPointer (V.ClArray a, fp : int) : int =
    case !(#fillPtr a) of
      NONE => failTypeVal ("(setf fill-pointer): array has no fill pointer", V.Arr (V.ClArray a), fpExpectedType ())
    | SOME _ =>
        if fp < 0 orelse fp > !(#totalSize a) then
          failErr ("(setf fill-pointer): " ^ Int.toString fp ^ " out of bounds")
        else (
          #fillPtr a := SOME fp;
          fp
        )

  fun adjustableP (V.ClArray a) : bool = #adjustable a

  fun displacement (V.ClArray a) : V.cl_array option * int =
    (!(#displacedTo a), !(#displacedOffset a))

  fun rowMajorIndex (V.ClArray a, subs : int list) : int =
    let
      val ds = !(#dims a)
      fun walk ([], [], acc) = acc
        | walk (d :: drest, s :: srest, acc) =
            if s < 0 orelse s >= d then
              failErr ("Array subscript " ^ Int.toString s ^ " out of bounds [0, " ^ Int.toString d ^ ")")
            else
              walk (drest, srest, acc * d + s)
        | walk _ = failErr "Array rank mismatch in subscript access"
    in
      walk (ds, subs, 0)
    end

  fun aref (a : V.cl_array, subs : int list) : V.cl_val =
    rowMajorAref (a, rowMajorIndex (a, subs))

  fun aset (a : V.cl_array, subs : int list, v : V.cl_val) : V.cl_val =
    rowMajorAset (a, rowMajorIndex (a, subs), v)

  fun vectorPush (v : V.cl_val, a as V.ClArray r) : int option =
    case !(#fillPtr r) of
      NONE => failTypeVal ("vector-push: array has no fill pointer", V.Arr a, fpExpectedType ())
    | SOME fp =>
        if fp >= !(#totalSize r) then NONE
        else (
          ignore (rowMajorAset (a, fp, v));
          #fillPtr r := SOME (fp + 1);
          SOME fp
        )

  fun growBacking (V.ClArray r, newSize : int) : unit =
    let
      val oldSize = !(#totalSize r)
      val newData = allocData (#elemType r, newSize, NONE)
      fun copyOld i =
        if i >= oldSize then ()
        else (
          writeDirect (newData, i, rowMajorAref (V.ClArray r, i));
          copyOld (i + 1)
        )
    in
      copyOld 0;
      #dims r := [newSize];
      #totalSize r := newSize;
      #data r := newData;
      #displacedTo r := NONE;
      #displacedOffset r := 0
    end

  fun vectorPushExtend (v : V.cl_val, a as V.ClArray r, extOpt : int option) : int =
    case !(#fillPtr r) of
      NONE => failTypeVal ("vector-push-extend: array has no fill pointer", V.Arr a, fpExpectedType ())
    | SOME fp =>
        let
          val curCap = !(#totalSize r)
          val () =
            if fp < curCap then ()
            else if not (#adjustable r) then
              failErr "vector-push-extend: vector is not adjustable"
            else
              let
                val ext =
                  case extOpt of
                    SOME e => if e > 0 then e else failErr "vector-push-extend: extension must be positive"
                  | NONE => Int.max (16, curCap)
              in
                growBacking (a, curCap + ext)
              end
        in
          ignore (rowMajorAset (a, fp, v));
          #fillPtr r := SOME (fp + 1);
          fp
        end

  fun vectorPop (a as V.ClArray r) : V.cl_val =
    case !(#fillPtr r) of
      NONE => failTypeVal ("vector-pop: array has no fill pointer", V.Arr a, fpExpectedType ())
    | SOME fp =>
        if fp <= 0 then failErr "vector-pop: fill pointer is 0"
        else
          let val fp' = fp - 1 in
            #fillPtr r := SOME fp';
            rowMajorAref (a, fp')
          end

  fun adjustArray (a as V.ClArray r, {dims, initialElement, initialContents, fillPtr, displacedTo, displacedOffset}) =
    let
      val newTotal = productDims dims
      val newFp =
        case fillPtr of
          NONE => !(#fillPtr r)
        | SOME NONE => !(#fillPtr r)
        | SOME (SOME fp) =>
            (case !(#fillPtr r) of
               NONE => failErr "adjust-array: array does not have a fill-pointer"
             | SOME _ => SOME fp)
      val () =
        case newFp of
          NONE => ()
        | SOME fp =>
            if List.length dims <> 1 then
              failErr "adjust-array: fill-pointer requires rank 1"
            else if fp < 0 orelse fp > newTotal then
              failErr "adjust-array: fill-pointer out of bounds"
            else ()
      val target =
        if #adjustable r then a
        else
          V.ClArray {
            id = V.freshObjId (),
            elemType = #elemType r,
            dims = ref (!(#dims r)),
            totalSize = ref (!(#totalSize r)),
            data = ref (!(#data r)),
            fillPtr = ref newFp,
            adjustable = false,
            displacedTo = ref (!(#displacedTo r)),
            displacedOffset = ref (!(#displacedOffset r))
          }
      val V.ClArray tr = target
    in
      case displacedTo of
        SOME (disp as V.ClArray dr) =>
          (if List.length (!(#dims r)) <> List.length dims then
             failErr "adjust-array: rank mismatch"
           else if #elemType dr <> #elemType r then
             failErr "adjust-array: displaced target element-type mismatch"
           else if displacedOffset < 0 orelse displacedOffset + newTotal > !(#totalSize dr) then
             failErr "adjust-array: displaced bounds exceed target array"
           else (
             #dims tr := dims;
             #totalSize tr := newTotal;
             #data tr := allocData (#elemType r, 0, NONE);
             #fillPtr tr := newFp;
             #displacedTo tr := SOME disp;
             #displacedOffset tr := displacedOffset;
             target
           ))
      | NONE =>
          let
            val newData = allocData (#elemType r, newTotal, initialElement)
            val () =
              case initialContents of
                SOME c =>
                  let
                    val tmp = V.ClArray {
                      id = 0, elemType = #elemType r, dims = ref dims, totalSize = ref newTotal,
                      data = ref newData, fillPtr = ref NONE, adjustable = false,
                      displacedTo = ref NONE, displacedOffset = ref 0
                    }
                  in
                    fillFromInitialContents (tmp, dims, c)
                  end
              | NONE =>
                  let
                    val oldDims = !(#dims r)
                  in
                    if List.length oldDims = List.length dims then
                      let
                        fun copySub (oldDs, newDs, acc) =
                          case (oldDs, newDs) of
                            ([], []) =>
                              let val subs = List.rev acc in
                                writeDirect (newData, rowMajorIndex (V.ClArray {
                                  id = 0, elemType = #elemType r, dims = ref dims, totalSize = ref newTotal,
                                  data = ref newData, fillPtr = ref NONE, adjustable = false,
                                  displacedTo = ref NONE, displacedOffset = ref 0
                                }, subs), aref (a, subs))
                              end
                          | (od :: ods, nd :: nds) =>
                              let
                                val lim = Int.min (od, nd)
                                fun lp i =
                                  if i >= lim then ()
                                  else (copySub (ods, nds, i :: acc); lp (i + 1))
                              in
                                lp 0
                              end
                          | _ => ()
                      in
                        copySub (oldDims, dims, [])
                      end
                    else
                      failErr "adjust-array: rank mismatch"
                  end
          in
            #dims tr := dims;
            #totalSize tr := newTotal;
            #data tr := newData;
            #fillPtr tr := newFp;
            #displacedTo tr := NONE;
            #displacedOffset tr := 0;
            target
          end
    end

  (* ---- All 16 bit-* boolean operations ---- *)

  fun resolveBitTarget (a1 as V.ClArray r1 : V.cl_array, target : bit_target) : V.cl_array =
    case target of
      BitInPlace => a1
    | BitFresh =>
        makeArray {
          dims = !(#dims r1),
          elemType = V.ElemBit,
          initialElement = NONE,
          initialContents = NONE,
          fillPtr = NONE,
          adjustable = false,
          displacedTo = NONE,
          displacedOffset = 0
        }
    | BitInto dst =>
        let val V.ClArray dr = dst in
          if #elemType dr <> V.ElemBit then
            failTypeVal ("bit op target must be bit-array", V.Arr dst, bitArrayExpectedType ())
          else if !(#dims dr) <> !(#dims r1) then
            failErr "bit op target dimensions do not match input dimensions"
          else dst
        end

  fun evalBitBool (opCode : int, b1 : int, b2 : int) : int =
    case opCode of
      0 => 0
    | 1 => 1
    | 2 => b1
    | 3 => b2
    | 4 => 1 - b1
    | 5 => 1 - b2
    | 6 => if b1 = 1 andalso b2 = 1 then 1 else 0
    | 7 => if b1 = 1 orelse b2 = 1 then 1 else 0
    | 8 => if b1 <> b2 then 1 else 0
    | 9 => if b1 = b2 then 1 else 0
    | 10 => if b1 = 1 andalso b2 = 1 then 0 else 1
    | 11 => if b1 = 1 orelse b2 = 1 then 0 else 1
    | 12 => if b1 = 0 andalso b2 = 1 then 1 else 0
    | 13 => if b1 = 1 andalso b2 = 0 then 1 else 0
    | 14 => if b1 = 0 orelse b2 = 1 then 1 else 0
    | 15 => if b1 = 1 orelse b2 = 0 then 1 else 0
    | _ => failErr ("bitOp: invalid opCode " ^ Int.toString opCode)

  fun readBitAt (a : V.cl_array, idx : int) : int =
    case rowMajorAref (a, idx) of
      V.Fixnum b => b
    | _ => 0

  fun bitOp (opCode : int, a1 as V.ClArray r1, a2 as V.ClArray r2, target : bit_target) : V.cl_array =
    if #elemType r1 <> V.ElemBit then
      failTypeVal ("bit op requires bit array", V.Arr a1, bitArrayExpectedType ())
    else if #elemType r2 <> V.ElemBit then
      failTypeVal ("bit op requires bit array", V.Arr a2, bitArrayExpectedType ())
    else if !(#dims r1) <> !(#dims r2) then
      failErr "bit op: array dimensions do not match"
    else
      let
        val dst = resolveBitTarget (a1, target)
        val n = !(#totalSize r1)
        fun lp i =
          if i >= n then ()
          else (
            ignore (rowMajorAset (dst, i, V.Fixnum (evalBitBool (opCode, readBitAt (a1, i), readBitAt (a2, i)))));
            lp (i + 1)
          )
      in
        lp 0;
        dst
      end

  fun bitNot (a as V.ClArray r, target : bit_target) : V.cl_array =
    if #elemType r <> V.ElemBit then
      failTypeVal ("bit-not: expected bit array", V.Arr a, bitArrayExpectedType ())
    else
      let
        val dst = resolveBitTarget (a, target)
        val n = !(#totalSize r)
        fun lp i =
          if i >= n then ()
          else (
            ignore (rowMajorAset (dst, i, V.Fixnum (1 - readBitAt (a, i))));
            lp (i + 1)
          )
      in
        lp 0;
        dst
      end
end
