(* Demand-loaded CSV/TSV (`lib/csv`) and JSON/NDJSON (`lib/json`) ingestion
   and serialization bridges for `Rel.t`.

   Implements: REL_IO *)
structure RelIo :> REL_IO =
struct
  (* ---- Growable Columnar Builders ---- *)

  val pow10Table : real vector = Vector.fromList [
    1.0,
    10.0,
    100.0,
    1000.0,
    10000.0,
    100000.0,
    1000000.0,
    10000000.0,
    100000000.0,
    1000000000.0,
    10000000000.0,
    100000000000.0,
    1000000000000.0,
    10000000000000.0,
    100000000000000.0,
    1000000000000000.0
  ]

  fun ensureBitmap (bmRef : Word8Array.array option ref, cap : int, rowIdx : int) : Word8Array.array =
    case !bmRef of
      SOME bm => bm
    | NONE =>
        let
          val nBytes = (cap + 7) div 8
          val bm = Word8Array.array (nBytes, 0w0)
          val fullBytes = rowIdx div 8
          val remBits = rowIdx mod 8
          fun fillFull i =
            if i >= fullBytes then ()
            else (Word8Array.update (bm, i, 0wxFF); fillFull (i + 1))
          val () = fillFull 0
          val () =
            if remBits > 0 then
              let
                val mask = Word8.- (Word8.<< (0w1, Word.fromInt remBits), 0w1)
              in
                Word8Array.update (bm, fullBytes, mask)
              end
            else ()
        in
          bmRef := SOME bm;
          bm
        end

  fun growBitmap (bmRef : Word8Array.array option ref, newCap : int) : unit =
    case !bmRef of
      NONE => ()
    | SOME oldBm =>
        let
          val newBytes = (newCap + 7) div 8
          val oldBytes = Word8Array.length oldBm
        in
          if newBytes <= oldBytes then ()
          else
            let
              val newBm = Word8Array.array (newBytes, 0w0)
            in
              Word8Array.copy {src = oldBm, dst = newBm, di = 0};
              bmRef := SOME newBm
            end
        end

  fun setValidBit (bmRef : Word8Array.array option ref, rowIdx : int) : unit =
    case !bmRef of
      NONE => ()
    | SOME bm =>
        let
          val bi = Word.toInt (Word.>> (Word.fromInt rowIdx, 0w3))
          val mask = Word8.<< (0w1, Word.andb (Word.fromInt rowIdx, 0w7))
        in
          Word8Array.update (bm, bi, Word8.orb (Word8Array.sub (bm, bi), mask))
        end

  fun finalizeBitmap (bmRef : Word8Array.array option ref, nullsRef : int ref, n : int) : Word8Vector.vector option * int =
    let
      val nc = !nullsRef
    in
      if nc = 0 orelse nc = n then (NONE, nc)
      else
        case !bmRef of
          NONE => (NONE, 0)
        | SOME bm =>
            let
              val nBytes = (n + 7) div 8
            in
              (SOME (Word8Vector.tabulate (nBytes, fn i => Word8Array.sub (bm, i))), nc)
            end
    end

  (* Slice-based string dictionary with zero-alloc lookup on cache hit *)
  type slice_dict = {
    buckets : int array ref,
    dict : string array ref,
    dictLen : int ref
  }

  val maxDictCardinality = 16384

  fun hashSlice64 (s : string, off : int, len : int) : word =
    let
      val finish = off + len
      fun loop (i, h : Word64.word) =
        if i >= finish then
          let val x = Random.hash h
          in Word.fromLarge (Word64.xorb (x, Word64.>> (x, 0w63)))
          end
        else
          let
            val b = Word64.fromInt (Char.ord (String.sub (s, i)))
            val h' = Word64.* (Word64.xorb (h, b), 0wx00000100000001B3)
          in
            loop (i + 1, h')
          end
    in
      loop (off, 0wxCBF29CE484222325)
    end

  fun sliceEqualsString (s : string, off : int, len : int, target : string) : bool =
    if len <> String.size target then false
    else
      let
        fun loop i =
          if i >= len then true
          else if String.sub (s, off + i) = String.sub (target, i) then loop (i + 1)
          else false
      in
        loop 0
      end

  fun newSliceDict () : slice_dict = {
    buckets = ref (Array.array (64, ~1)),
    dict = ref (Array.array (32, "")),
    dictLen = ref 0
  }

  fun rehashSliceDict (sd : slice_dict) : unit =
    let
      val oldB = !(#buckets sd)
      val newCap = Array.length oldB * 2
      val mask = Word.fromInt (newCap - 1)
      val newB = Array.array (newCap, ~1)
      val dArr = !(#dict sd)
      val nDict = !(#dictLen sd)
      fun insertCode (code : int) : unit =
        let
          val str = Array.sub (dArr, code)
          val h = hashSlice64 (str, 0, String.size str)
          fun probe idx =
            let
              val cur = Array.sub (newB, idx)
            in
              if cur < 0 then Array.update (newB, idx, code)
              else probe (Word.toInt (Word.andb (Word.fromInt (idx + 1), mask)))
            end
        in
          probe (Word.toInt (Word.andb (h, mask)))
        end
      fun loop i =
        if i >= nDict then ()
        else (insertCode i; loop (i + 1))
    in
      loop 0;
      #buckets sd := newB
    end

  (* Returns ~1 if cardinality exceeds maxDictCardinality, else code >= 0 *)
  fun internSlice (sd : slice_dict, s : string, off : int, len : int) : int =
    let
      val b = !(#buckets sd)
      val bCap = Array.length b
      val mask = Word.fromInt (bCap - 1)
      val h = hashSlice64 (s, off, len)
      val dArr = !(#dict sd)
      fun probe idx =
        let
          val code = Array.sub (b, idx)
        in
          if code < 0 then
            let
              val nDict = !(#dictLen sd)
            in
              if nDict >= maxDictCardinality then ~1
              else
                let
                  val str = if len = 0 then "" else String.substring (s, off, len)
                  val dCap = Array.length dArr
                  val dArr' =
                    if nDict < dCap then dArr
                    else
                      let
                        val na = Array.array (dCap * 2, "")
                      in
                        Array.copy {src = dArr, dst = na, di = 0};
                        #dict sd := na;
                        na
                      end
                in
                  Array.update (dArr', nDict, str);
                  Array.update (b, idx, nDict);
                  #dictLen sd := nDict + 1;
                  if (nDict + 1) * 2 >= bCap then rehashSliceDict sd else ();
                  nDict
                end
            end
          else if sliceEqualsString (s, off, len, Array.sub (dArr, code)) then
            code
          else
            probe (Word.toInt (Word.andb (Word.fromInt (idx + 1), mask)))
        end
    in
      probe (Word.toInt (Word.andb (h, mask)))
    end

  datatype str_storage =
      SDict of slice_dict * int array ref
    | SFlat of string array ref

  datatype col_builder =
      BInt of {name : string, arr : int array ref, len : int ref,
               bm : Word8Array.array option ref, nulls : int ref}
    | BInt64 of {name : string, arr : Int64Array.array ref, len : int ref,
                 bm : Word8Array.array option ref, nulls : int ref}
    | BReal of {name : string, arr : RealArray.array ref, len : int ref,
                bm : Word8Array.array option ref, nulls : int ref}
    | BBool of {name : string, bytes : Word8Array.array ref, rowCap : int ref, len : int ref,
                bm : Word8Array.array option ref, nulls : int ref}
    | BString of {name : string, store : str_storage ref, len : int ref,
                  bm : Word8Array.array option ref, nulls : int ref}
    | BDate of {name : string, arr : int array ref, len : int ref,
                bm : Word8Array.array option ref, nulls : int ref}
    | BInstant of {name : string, arr : DateTime.instant array ref, len : int ref,
                   bm : Word8Array.array option ref, nulls : int ref}
    | BRational of {name : string, arr : Rational.t array ref, len : int ref,
                    bm : Word8Array.array option ref, nulls : int ref}

  val initCap = 256

  fun makeBuilder (c : RelCol.any_col) : col_builder =
    let
      val nm = RelCol.anyName c
      val k = RelCol.anyKind c
    in
      case k of
        RelCol.KInt =>
          BInt {name = nm, arr = ref (Array.array (initCap, 0)), len = ref 0,
                bm = ref NONE, nulls = ref 0}
      | RelCol.KInt64 =>
          BInt64 {name = nm, arr = ref (Int64Array.array (initCap, Int64.fromInt 0)), len = ref 0,
                  bm = ref NONE, nulls = ref 0}
      | RelCol.KReal =>
          BReal {name = nm, arr = ref (RealArray.array (initCap, 0.0)), len = ref 0,
                 bm = ref NONE, nulls = ref 0}
      | RelCol.KBool =>
          BBool {name = nm, bytes = ref (Word8Array.array ((initCap + 7) div 8, 0w0)),
                 rowCap = ref initCap, len = ref 0, bm = ref NONE, nulls = ref 0}
      | RelCol.KString =>
          BString {name = nm, store = ref (SDict (newSliceDict (), ref (Array.array (initCap, 0)))),
                   len = ref 0, bm = ref NONE, nulls = ref 0}
      | RelCol.KDate =>
          BDate {name = nm, arr = ref (Array.array (initCap, 0)), len = ref 0,
                 bm = ref NONE, nulls = ref 0}
      | RelCol.KInstant =>
          BInstant {name = nm, arr = ref (Array.array (initCap, DateTime.unixEpochInstant)), len = ref 0,
                    bm = ref NONE, nulls = ref 0}
      | RelCol.KRational =>
          BRational {name = nm, arr = ref (Array.array (initCap, Rational.zero)), len = ref 0,
                     bm = ref NONE, nulls = ref 0}
      | _ =>
          raise RelCol.TypeMismatch ("RelIo: unsupported column kind '" ^ RelCol.kindToString k
                                     ^ "' for column '" ^ nm ^ "'")
    end

  fun builderName (b : col_builder) : string =
    case b of
      BInt {name, ...} => name
    | BInt64 {name, ...} => name
    | BReal {name, ...} => name
    | BBool {name, ...} => name
    | BString {name, ...} => name
    | BDate {name, ...} => name
    | BInstant {name, ...} => name
    | BRational {name, ...} => name

  fun builderKindStr (b : col_builder) : string =
    case b of
      BInt _ => "int"
    | BInt64 _ => "int64"
    | BReal _ => "real"
    | BBool _ => "bool"
    | BString _ => "string"
    | BDate _ => "date"
    | BInstant _ => "instant"
    | BRational _ => "rational"

  fun pushIntVal (arrRef, lenRef, bmRef, v : int) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = Array.length a
      val a' =
        if n < cap then a
        else
          let
            val newCap = cap * 2
            val na = Array.array (newCap, 0)
          in
            Array.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, newCap);
            na
          end
    in
      Array.update (a', n, v);
      setValidBit (bmRef, n);
      lenRef := n + 1
    end

  fun pushIntNull (arrRef, lenRef, bmRef, nullsRef) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = Array.length a
      val newCap =
        if n < cap then cap
        else
          let
            val nc = cap * 2
            val na = Array.array (nc, 0)
          in
            Array.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, nc);
            nc
          end
    in
      ignore (ensureBitmap (bmRef, newCap, n));
      nullsRef := !nullsRef + 1;
      lenRef := n + 1
    end

  fun pushInt64Val (arrRef, lenRef, bmRef, v : Int64.int) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = Int64Array.length a
      val a' =
        if n < cap then a
        else
          let
            val newCap = cap * 2
            val na = Int64Array.array (newCap, Int64.fromInt 0)
          in
            Int64Array.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, newCap);
            na
          end
    in
      Int64Array.update (a', n, v);
      setValidBit (bmRef, n);
      lenRef := n + 1
    end

  fun pushInt64Null (arrRef, lenRef, bmRef, nullsRef) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = Int64Array.length a
      val newCap =
        if n < cap then cap
        else
          let
            val nc = cap * 2
            val na = Int64Array.array (nc, Int64.fromInt 0)
          in
            Int64Array.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, nc);
            nc
          end
    in
      ignore (ensureBitmap (bmRef, newCap, n));
      nullsRef := !nullsRef + 1;
      lenRef := n + 1
    end

  fun pushRealVal (arrRef, lenRef, bmRef, v : real) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = RealArray.length a
      val a' =
        if n < cap then a
        else
          let
            val newCap = cap * 2
            val na = RealArray.array (newCap, 0.0)
          in
            RealArray.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, newCap);
            na
          end
    in
      RealArray.update (a', n, v);
      setValidBit (bmRef, n);
      lenRef := n + 1
    end

  fun pushRealNull (arrRef, lenRef, bmRef, nullsRef) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = RealArray.length a
      val newCap =
        if n < cap then cap
        else
          let
            val nc = cap * 2
            val na = RealArray.array (nc, 0.0)
          in
            RealArray.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, nc);
            nc
          end
    in
      ignore (ensureBitmap (bmRef, newCap, n));
      nullsRef := !nullsRef + 1;
      lenRef := n + 1
    end

  fun pushBoolVal (bytesRef, rowCapRef, lenRef, bmRef, v : bool) : unit =
    let
      val n = !lenRef
      val cap = !rowCapRef
      val bArr =
        if n < cap then !bytesRef
        else
          let
            val newCap = cap * 2
            val oldB = !bytesRef
            val newB = Word8Array.array ((newCap + 7) div 8, 0w0)
          in
            Word8Array.copy {src = oldB, dst = newB, di = 0};
            bytesRef := newB;
            rowCapRef := newCap;
            growBitmap (bmRef, newCap);
            newB
          end
    in
      (if v then
         let
           val bi = Word.toInt (Word.>> (Word.fromInt n, 0w3))
           val mask = Word8.<< (0w1, Word.andb (Word.fromInt n, 0w7))
         in
           Word8Array.update (bArr, bi, Word8.orb (Word8Array.sub (bArr, bi), mask))
         end
       else ());
      setValidBit (bmRef, n);
      lenRef := n + 1
    end

  fun pushBoolNull (bytesRef, rowCapRef, lenRef, bmRef, nullsRef) : unit =
    let
      val n = !lenRef
      val cap = !rowCapRef
      val newCap =
        if n < cap then cap
        else
          let
            val nc = cap * 2
            val oldB = !bytesRef
            val newB = Word8Array.array ((nc + 7) div 8, 0w0)
          in
            Word8Array.copy {src = oldB, dst = newB, di = 0};
            bytesRef := newB;
            rowCapRef := nc;
            growBitmap (bmRef, nc);
            nc
          end
    in
      ignore (ensureBitmap (bmRef, newCap, n));
      nullsRef := !nullsRef + 1;
      lenRef := n + 1
    end

  fun pushGenericVal (arrRef, dummy, lenRef, bmRef, v) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = Array.length a
      val a' =
        if n < cap then a
        else
          let
            val newCap = cap * 2
            val na = Array.array (newCap, dummy)
          in
            Array.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, newCap);
            na
          end
    in
      Array.update (a', n, v);
      setValidBit (bmRef, n);
      lenRef := n + 1
    end

  fun pushGenericNull (arrRef, dummy, lenRef, bmRef, nullsRef) : unit =
    let
      val n = !lenRef
      val a = !arrRef
      val cap = Array.length a
      val newCap =
        if n < cap then cap
        else
          let
            val nc = cap * 2
            val na = Array.array (nc, dummy)
          in
            Array.copy {src = a, dst = na, di = 0};
            arrRef := na;
            growBitmap (bmRef, nc);
            nc
          end
    in
      ignore (ensureBitmap (bmRef, newCap, n));
      nullsRef := !nullsRef + 1;
      lenRef := n + 1
    end

  fun switchStringToFlat (storeRef : str_storage ref, sd : slice_dict, codesArr : int array, n : int) : string array =
    let
      val cap = Array.length codesArr
      val flat = Array.array (cap, "")
      val dArr = !(#dict sd)
      fun fill i =
        if i >= n then ()
        else (Array.update (flat, i, Array.sub (dArr, Array.sub (codesArr, i))); fill (i + 1))
    in
      fill 0;
      storeRef := SFlat (ref flat);
      flat
    end

  fun pushStringSlice (storeRef, lenRef, bmRef, s : string, off : int, slen : int) : unit =
    let
      val n = !lenRef
    in
      case !storeRef of
        SDict (sd, codesRef) =>
          let
            val code = internSlice (sd, s, off, slen)
          in
            if code >= 0 then
              let
                val cArr = !codesRef
                val cap = Array.length cArr
                val cArr' =
                  if n < cap then cArr
                  else
                    let
                      val newCap = cap * 2
                      val na = Array.array (newCap, 0)
                    in
                      Array.copy {src = cArr, dst = na, di = 0};
                      codesRef := na;
                      growBitmap (bmRef, newCap);
                      na
                    end
              in
                Array.update (cArr', n, code);
                setValidBit (bmRef, n);
                lenRef := n + 1
              end
            else
              let
                val flat = switchStringToFlat (storeRef, sd, !codesRef, n)
                val str = if slen = 0 then "" else String.substring (s, off, slen)
                val cap = Array.length flat
                val flat' =
                  if n < cap then flat
                  else
                    let
                      val newCap = cap * 2
                      val na = Array.array (newCap, "")
                    in
                      Array.copy {src = flat, dst = na, di = 0};
                      storeRef := SFlat (ref na);
                      growBitmap (bmRef, newCap);
                      na
                    end
              in
                Array.update (flat', n, str);
                setValidBit (bmRef, n);
                lenRef := n + 1
              end
          end
      | SFlat flatRef =>
          let
            val str = if slen = 0 then "" else String.substring (s, off, slen)
            val flat = !flatRef
            val cap = Array.length flat
            val flat' =
              if n < cap then flat
              else
                let
                  val newCap = cap * 2
                  val na = Array.array (newCap, "")
                in
                  Array.copy {src = flat, dst = na, di = 0};
                  flatRef := na;
                  growBitmap (bmRef, newCap);
                  na
                end
          in
            Array.update (flat', n, str);
            setValidBit (bmRef, n);
            lenRef := n + 1
          end
    end

  fun pushStringNull (storeRef, lenRef, bmRef, nullsRef) : unit =
    let
      val n = !lenRef
      val newCap =
        case !storeRef of
          SDict (_, codesRef) =>
            let
              val cArr = !codesRef
              val cap = Array.length cArr
            in
              if n < cap then cap
              else
                let
                  val nc = cap * 2
                  val na = Array.array (nc, 0)
                in
                  Array.copy {src = cArr, dst = na, di = 0};
                  codesRef := na;
                  growBitmap (bmRef, nc);
                  nc
                end
            end
        | SFlat flatRef =>
            let
              val flat = !flatRef
              val cap = Array.length flat
            in
              if n < cap then cap
              else
                let
                  val nc = cap * 2
                  val na = Array.array (nc, "")
                in
                  Array.copy {src = flat, dst = na, di = 0};
                  flatRef := na;
                  growBitmap (bmRef, nc);
                  nc
                end
            end
    in
      ignore (ensureBitmap (bmRef, newCap, n));
      nullsRef := !nullsRef + 1;
      lenRef := n + 1
    end

  fun pushBuilderNull (b : col_builder) : unit =
    case b of
      BInt {arr, len, bm, nulls, ...} => pushIntNull (arr, len, bm, nulls)
    | BInt64 {arr, len, bm, nulls, ...} => pushInt64Null (arr, len, bm, nulls)
    | BReal {arr, len, bm, nulls, ...} => pushRealNull (arr, len, bm, nulls)
    | BBool {bytes, rowCap, len, bm, nulls, ...} => pushBoolNull (bytes, rowCap, len, bm, nulls)
    | BString {store, len, bm, nulls, ...} => pushStringNull (store, len, bm, nulls)
    | BDate {arr, len, bm, nulls, ...} => pushIntNull (arr, len, bm, nulls)
    | BInstant {arr, len, bm, nulls, ...} => pushGenericNull (arr, DateTime.unixEpochInstant, len, bm, nulls)
    | BRational {arr, len, bm, nulls, ...} => pushGenericNull (arr, Rational.zero, len, bm, nulls)

  fun finalizeBuilder (b : col_builder) : RelCol.col_data =
    case b of
      BInt {name, arr, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.int name), n)
          else
            let
              val a = !arr
              val vec =
                if n = Array.length a then Array.vector a
                else Vector.tabulate (n, fn i => Array.sub (a, i))
            in
              RelColInternal.fromIntVecOpt (name, vec, bmOpt, nc)
            end
        end
    | BInt64 {name, arr, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.int64 name), n)
          else
            let
              val a = !arr
              val vec =
                if n = Int64Array.length a then Int64Array.vector a
                else Int64Vector.tabulate (n, fn i => Int64Array.sub (a, i))
            in
              RelColInternal.fromInt64VecOpt (name, vec, bmOpt, nc)
            end
        end
    | BReal {name, arr, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.real name), n)
          else
            let
              val a = !arr
              val vec =
                if n = RealArray.length a then RealArray.vector a
                else RealVector.tabulate (n, fn i => RealArray.sub (a, i))
            in
              RelColInternal.fromRealVecOpt (name, vec, bmOpt, nc)
            end
        end
    | BBool {name, bytes, len, bm, nulls, ...} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.bool name), n)
          else
            let
              val bArr = !bytes
              val nBytes = (n + 7) div 8
              val vec =
                if nBytes = Word8Array.length bArr then Word8Array.vector bArr
                else Word8Vector.tabulate (nBytes, fn i => Word8Array.sub (bArr, i))
            in
              RelColInternal.fromBoolBytesOpt (name, vec, n, bmOpt, nc)
            end
        end
    | BString {name, store, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.string name), n)
          else
            case !store of
              SDict (sd, codesRef) =>
                let
                  val nDict = !(#dictLen sd)
                  val dArr = !(#dict sd)
                  val cArr = !codesRef
                in
                  if n >= 32 andalso nDict <= Int.min (n div 2, maxDictCardinality) then
                    let
                      val dictVec = Vector.tabulate (nDict, fn i => Array.sub (dArr, i))
                      val codeVec =
                        if n = Array.length cArr then Array.vector cArr
                        else Vector.tabulate (n, fn i => Array.sub (cArr, i))
                    in
                      RelColInternal.fromStringDictOpt (name, dictVec, codeVec, bmOpt, nc)
                    end
                  else
                    let
                      val strVec = Vector.tabulate (n, fn i => Array.sub (dArr, Array.sub (cArr, i)))
                    in
                      RelColInternal.fromStringVecOpt (name, strVec, bmOpt, nc)
                    end
                end
            | SFlat flatRef =>
                let
                  val flat = !flatRef
                  val strVec =
                    if n = Array.length flat then Array.vector flat
                    else Vector.tabulate (n, fn i => Array.sub (flat, i))
                in
                  RelColInternal.fromStringVecOpt (name, strVec, bmOpt, nc)
                end
        end
    | BDate {name, arr, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.date name), n)
          else
            let
              val a = !arr
              val vec =
                if n = Array.length a then Array.vector a
                else Vector.tabulate (n, fn i => Array.sub (a, i))
            in
              RelColInternal.fromDateVecOpt (name, vec, bmOpt, nc)
            end
        end
    | BInstant {name, arr, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.instant name), n)
          else
            let
              val a = !arr
              val vec =
                if n = Array.length a then Array.vector a
                else Vector.tabulate (n, fn i => Array.sub (a, i))
            in
              RelColInternal.fromInstantVecOpt (name, vec, bmOpt, nc)
            end
        end
    | BRational {name, arr, len, bm, nulls} =>
        let
          val n = !len
          val (bmOpt, nc) = finalizeBitmap (bm, nulls, n)
        in
          if nc = n andalso n > 0 then
            RelColInternal.makeAllNull (RelCol.any (RelCol.rational name), n)
          else
            let
              val a = !arr
              val vec =
                if n = Array.length a then Array.vector a
                else Vector.tabulate (n, fn i => Array.sub (a, i))
            in
              RelColInternal.fromRationalVecOpt (name, vec, bmOpt, nc)
            end
        end

  (* ---- Zero-Allocation Slice Parsers ---- *)

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"
  fun digitVal (c : char) : int = Char.ord c - 48

  fun parseIntSlice (s : string, off : int, len : int) : int option =
    if len <= 0 then NONE
    else
      let
        val finish = off + len
        val c0 = String.sub (s, off)
        val (neg, start) =
          if c0 = #"-" orelse c0 = #"~" then (true, off + 1)
          else if c0 = #"+" then (false, off + 1)
          else (false, off)
      in
        if start >= finish then NONE
        else
          let
            fun go (i, acc) =
              if i >= finish then
                if neg then SOME acc else (SOME (~acc) handle Overflow => NONE)
              else
                let
                  val c = String.sub (s, i)
                in
                  if isDigit c then go (i + 1, acc * 10 - digitVal c)
                  else NONE
                end
          in
            go (start, 0) handle Overflow => NONE
          end
      end

  fun parseInt64Slice (s : string, off : int, len : int) : Int64.int option =
    if len <= 0 then NONE
    else
      let
        val finish = off + len
        val c0 = String.sub (s, off)
        val (neg, start) =
          if c0 = #"-" orelse c0 = #"~" then (true, off + 1)
          else if c0 = #"+" then (false, off + 1)
          else (false, off)
        val ten = Int64.fromInt 10
      in
        if start >= finish then NONE
        else
          let
            fun go (i, acc : Int64.int) =
              if i >= finish then
                if neg then SOME acc else (SOME (Int64.~ acc) handle Overflow => NONE)
              else
                let
                  val c = String.sub (s, i)
                in
                  if isDigit c then
                    go (i + 1, Int64.- (Int64.* (acc, ten), Int64.fromInt (digitVal c)))
                  else NONE
                end
          in
            go (start, Int64.fromInt 0) handle Overflow => NONE
          end
      end

  fun isValidFloatSlice (s : string, off : int, len : int) : bool =
    if len <= 0 then false
    else
      let
        val finish = off + len
        val c0 = String.sub (s, off)
        val start = if c0 = #"-" orelse c0 = #"~" orelse c0 = #"+" then off + 1 else off
        fun scanDigits (i, cnt) =
          if i < finish andalso isDigit (String.sub (s, i)) then
            scanDigits (i + 1, cnt + 1)
          else (i, cnt)
        val (i1, intDigits) = scanDigits (start, 0)
        val (i2, fracDigits) =
          if i1 < finish andalso String.sub (s, i1) = #"." then
            scanDigits (i1 + 1, 0)
          else (i1, 0)
      in
        if intDigits = 0 andalso fracDigits = 0 then
          let
            val sub = if start < finish then String.substring (s, start, finish - start) else ""
            val lower = String.map Char.toLower sub
          in
            lower = "inf" orelse lower = "infinity" orelse lower = "nan"
          end
        else if i2 = finish then true
        else
          let
            val ec = String.sub (s, i2)
          in
            if ec <> #"e" andalso ec <> #"E" then false
            else
              let
                val eStart = i2 + 1
              in
                if eStart >= finish then false
                else
                  let
                    val ec1 = String.sub (s, eStart)
                    val eDigitsStart =
                      if ec1 = #"+" orelse ec1 = #"-" orelse ec1 = #"~" then eStart + 1 else eStart
                    val (i3, expDigits) = scanDigits (eDigitsStart, 0)
                  in
                    i3 = finish andalso expDigits > 0
                  end
              end
          end
      end

  fun normalizeDotForSmlReal (sub : string) : string =
    let
      val n = String.size sub
      fun findDot i =
        if i >= n then ~1
        else if String.sub (sub, i) = #"." then i
        else findDot (i + 1)
      val dotIdx = findDot 0
    in
      if dotIdx < 0 then sub
      else if dotIdx + 1 >= n then
        sub ^ "0"
      else
        let val nextC = String.sub (sub, dotIdx + 1)
        in
          if nextC = #"e" orelse nextC = #"E" then
            String.substring (sub, 0, dotIdx + 1) ^ "0" ^ String.extract (sub, dotIdx + 1, NONE)
          else sub
        end
    end

  fun parseRealFallback (s : string, off : int, len : int) : real option =
    if not (isValidFloatSlice (s, off, len)) then NONE
    else
      let
        val norm = normalizeDotForSmlReal (String.substring (s, off, len))
      in
        case Real.scan Substring.getc (Substring.full norm) of
          SOME (v, rest) => if Substring.isEmpty rest then SOME v else NONE
        | NONE => NONE
      end

  fun parseRealSlice (s : string, off : int, len : int) : real option =
    if len <= 0 then NONE
    else
      let
        val finish = off + len
        val c0 = String.sub (s, off)
        val (neg, start) =
          if c0 = #"-" orelse c0 = #"~" then (true, off + 1)
          else if c0 = #"+" then (false, off + 1)
          else (false, off)
        fun scanFast (i, mant, totalDigs, fracDigs, sawDot) : real option =
          if i >= finish then
            if totalDigs = 0 then NONE
            else
              let
                val v =
                  if fracDigs = 0 then Real.fromInt mant
                  else Real.fromInt mant / Vector.sub (pow10Table, fracDigs)
              in
                SOME (if neg then ~v else v)
              end
          else
            let
              val c = String.sub (s, i)
            in
              if isDigit c then
                let
                  val totalDigs' = totalDigs + 1
                in
                  if totalDigs' > 15 then
                    parseRealFallback (s, off, len)
                  else
                    scanFast (i + 1, mant * 10 + digitVal c, totalDigs',
                              if sawDot then fracDigs + 1 else fracDigs, sawDot)
                end
              else if c = #"." andalso not sawDot then
                scanFast (i + 1, mant, totalDigs, fracDigs, true)
              else
                parseRealFallback (s, off, len)
            end
      in
        if start >= finish then NONE
        else scanFast (start, 0, 0, 0, false)
      end

  fun parseBoolSlice (s : string, off : int, len : int) : bool option =
    if len = 1 then
      let val c = String.sub (s, off)
      in if c = #"1" then SOME true else if c = #"0" then SOME false else NONE end
    else if len = 4 then
      let
        val c0 = Char.toLower (String.sub (s, off))
        val c1 = Char.toLower (String.sub (s, off + 1))
        val c2 = Char.toLower (String.sub (s, off + 2))
        val c3 = Char.toLower (String.sub (s, off + 3))
      in
        if c0 = #"t" andalso c1 = #"r" andalso c2 = #"u" andalso c3 = #"e" then SOME true
        else NONE
      end
    else if len = 5 then
      let
        val c0 = Char.toLower (String.sub (s, off))
        val c1 = Char.toLower (String.sub (s, off + 1))
        val c2 = Char.toLower (String.sub (s, off + 2))
        val c3 = Char.toLower (String.sub (s, off + 3))
        val c4 = Char.toLower (String.sub (s, off + 4))
      in
        if c0 = #"f" andalso c1 = #"a" andalso c2 = #"l" andalso c3 = #"s" andalso c4 = #"e" then SOME false
        else NONE
      end
    else NONE

  fun parseDateSlice (s : string, off : int, len : int) : int option =
    if len = 10 andalso String.sub (s, off + 4) = #"-" andalso String.sub (s, off + 7) = #"-" then
      let
        val c0 = String.sub (s, off)
        val c1 = String.sub (s, off + 1)
        val c2 = String.sub (s, off + 2)
        val c3 = String.sub (s, off + 3)
        val c5 = String.sub (s, off + 5)
        val c6 = String.sub (s, off + 6)
        val c8 = String.sub (s, off + 8)
        val c9 = String.sub (s, off + 9)
      in
        if isDigit c0 andalso isDigit c1 andalso isDigit c2 andalso isDigit c3
           andalso isDigit c5 andalso isDigit c6 andalso isDigit c8 andalso isDigit c9 then
          let
            val y = digitVal c0 * 1000 + digitVal c1 * 100 + digitVal c2 * 10 + digitVal c3
            val m = digitVal c5 * 10 + digitVal c6
            val d = digitVal c8 * 10 + digitVal c9
          in
            Option.map CivilDate.toRataDie (CivilDate.fromYmdOpt {year = y, month = m, day = d})
          end
        else NONE
      end
    else if len > 10 then
      (SOME (CivilDate.toRataDie (CalendarFormat.fromIsoDate (String.substring (s, off, len))))
       handle CivilDate.CalendarError _ => NONE)
    else NONE

  fun parseInstantString (str : string) : DateTime.instant option =
    (SOME (CalendarFormat.fromRfc3339
             {leapMode = DateTime.ClampTo59_999999999,
              leapTable = DateTime.defaultIersLeapTable} str)
     handle CivilDate.CalendarError _ =>
       (SOME (DateTime.instantFromUtcPlain
                (CalendarFormat.fromIsoPlain DateTime.ClampTo59_999999999 str))
        handle CivilDate.CalendarError _ => NONE))

  (* ---- Missing-Token Checking ---- *)

  type missing_matcher = {
    allowEmpty : bool,
    tokens : string list,
    checkBeforeScalar : bool
  }

  fun makeMissingMatcher (opts : Csv.options) : missing_matcher =
    let
      val toks = #missingTokens opts
      val allowEmpty = List.exists (fn t => t = "") toks
      val nonEmpty = List.filter (fn t => t <> "") toks
      fun mightCollide (t : string) : bool =
        let val c = String.sub (t, 0)
        in
          isDigit c orelse c = #"+" orelse c = #"-" orelse c = #"~" orelse c = #"."
          orelse c = #"t" orelse c = #"T" orelse c = #"f" orelse c = #"F"
          orelse c = #"i" orelse c = #"I" orelse c = #"n" orelse c = #"N"
        end
      (* Standard tokens like "NA", "N/A", "null", "NULL", "NaN": only "NaN"/"nan" overlaps with float/bool/int?
         "NaN" overlaps with parseRealSlice's "nan", so checkBeforeScalar handles any potential collision safely. *)
      val checkBeforeScalar =
        List.exists (fn t =>
          let val lower = String.map Char.toLower t
          in
            lower = "nan" orelse lower = "inf" orelse lower = "infinity"
            orelse lower = "true" orelse lower = "false"
            orelse (String.size t > 0 andalso mightCollide t
                    andalso not (String.isPrefix "n" lower))
          end) nonEmpty
    in
      {allowEmpty = allowEmpty, tokens = nonEmpty, checkBeforeScalar = checkBeforeScalar}
    end

  fun isMissingSliceFast (m : missing_matcher, s : string, off : int, len : int) : bool =
    if len = 0 then #allowEmpty m
    else
      let
        fun loop [] = false
          | loop (tok :: rest) =
              if sliceEqualsString (s, off, len, tok) then true
              else loop rest
      in
        loop (#tokens m)
      end

  fun pushCellSlice (m : missing_matcher, rowIdx : int, b : col_builder,
                     s : string, off : int, len : int) : unit =
    let
      fun badParse () =
        raise Rel.ExecError ("RelIo: invalid " ^ builderKindStr b ^ " value '"
                             ^ String.substring (s, off, len) ^ "' in column '"
                             ^ builderName b ^ "' at row " ^ Int.toString rowIdx)
    in
      case b of
        BString {store, len = lenRef, bm, nulls, ...} =>
          if isMissingSliceFast (m, s, off, len) then
            pushStringNull (store, lenRef, bm, nulls)
          else
            pushStringSlice (store, lenRef, bm, s, off, len)
      | BInt {arr, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushIntNull (arr, lenRef, bm, nulls) else badParse ()
          else if #checkBeforeScalar m andalso isMissingSliceFast (m, s, off, len) then
            pushIntNull (arr, lenRef, bm, nulls)
          else
            (case parseIntSlice (s, off, len) of
               SOME v => pushIntVal (arr, lenRef, bm, v)
             | NONE =>
                 if not (#checkBeforeScalar m) andalso isMissingSliceFast (m, s, off, len) then
                   pushIntNull (arr, lenRef, bm, nulls)
                 else badParse ())
      | BInt64 {arr, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushInt64Null (arr, lenRef, bm, nulls) else badParse ()
          else if #checkBeforeScalar m andalso isMissingSliceFast (m, s, off, len) then
            pushInt64Null (arr, lenRef, bm, nulls)
          else
            (case parseInt64Slice (s, off, len) of
               SOME v => pushInt64Val (arr, lenRef, bm, v)
             | NONE =>
                 if not (#checkBeforeScalar m) andalso isMissingSliceFast (m, s, off, len) then
                   pushInt64Null (arr, lenRef, bm, nulls)
                 else badParse ())
      | BReal {arr, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushRealNull (arr, lenRef, bm, nulls) else badParse ()
          else if #checkBeforeScalar m andalso isMissingSliceFast (m, s, off, len) then
            pushRealNull (arr, lenRef, bm, nulls)
          else
            (case parseRealSlice (s, off, len) of
               SOME v => pushRealVal (arr, lenRef, bm, v)
             | NONE =>
                 if not (#checkBeforeScalar m) andalso isMissingSliceFast (m, s, off, len) then
                   pushRealNull (arr, lenRef, bm, nulls)
                 else badParse ())
      | BBool {bytes, rowCap, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushBoolNull (bytes, rowCap, lenRef, bm, nulls) else badParse ()
          else if #checkBeforeScalar m andalso isMissingSliceFast (m, s, off, len) then
            pushBoolNull (bytes, rowCap, lenRef, bm, nulls)
          else
            (case parseBoolSlice (s, off, len) of
               SOME v => pushBoolVal (bytes, rowCap, lenRef, bm, v)
             | NONE =>
                 if not (#checkBeforeScalar m) andalso isMissingSliceFast (m, s, off, len) then
                   pushBoolNull (bytes, rowCap, lenRef, bm, nulls)
                 else badParse ())
      | BDate {arr, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushIntNull (arr, lenRef, bm, nulls) else badParse ()
          else if #checkBeforeScalar m andalso isMissingSliceFast (m, s, off, len) then
            pushIntNull (arr, lenRef, bm, nulls)
          else
            (case parseDateSlice (s, off, len) of
               SOME v => pushIntVal (arr, lenRef, bm, v)
             | NONE =>
                 if not (#checkBeforeScalar m) andalso isMissingSliceFast (m, s, off, len) then
                   pushIntNull (arr, lenRef, bm, nulls)
                 else badParse ())
      | BInstant {arr, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushGenericNull (arr, DateTime.unixEpochInstant, lenRef, bm, nulls) else badParse ()
          else if isMissingSliceFast (m, s, off, len) then
            pushGenericNull (arr, DateTime.unixEpochInstant, lenRef, bm, nulls)
          else
            (case parseInstantString (String.substring (s, off, len)) of
               SOME v => pushGenericVal (arr, DateTime.unixEpochInstant, lenRef, bm, v)
             | NONE => badParse ())
      | BRational {arr, len = lenRef, bm, nulls, ...} =>
          if len = 0 then
            if #allowEmpty m then pushGenericNull (arr, Rational.zero, lenRef, bm, nulls) else badParse ()
          else if isMissingSliceFast (m, s, off, len) then
            pushGenericNull (arr, Rational.zero, lenRef, bm, nulls)
          else
            (case Rational.fromString (String.substring (s, off, len)) of
               SOME v => pushGenericVal (arr, Rational.zero, lenRef, bm, v)
             | NONE => badParse ())
    end

  fun checkUniqueSchema (schema : RelCol.any_col list) : unit =
    let
      val seen = StringTable.new (List.length schema * 2 + 4)
    in
      List.app (fn c =>
        let val nm = RelCol.anyName c
        in
          if StringTable.member (seen, nm) then
            raise Rel.SchemaError ("RelIo: duplicate column name '" ^ nm ^ "' in schema")
          else
            StringTable.insert (seen, nm, ())
        end) schema
    end

  (* ---- CSV / TSV Ingestion & Serialization ---- *)

  fun fromCsvString {schema : RelCol.any_col list, options : Csv.options} (text : string) : Rel.t =
    let
      val () = checkUniqueSchema schema
      val ncols = List.length schema
      val builders = Vector.fromList (List.map makeBuilder schema)
      val matcher = makeMissingMatcher options
      fun onRow (rowIdx : int, slices : Substring.substring vector, ()) : unit =
        let
          val nSlices = Vector.length slices
          val () =
            if nSlices > ncols then
              raise Csv.CsvError ("RelIo.fromCsvString: row " ^ Int.toString rowIdx
                                  ^ " has " ^ Int.toString nSlices
                                  ^ " fields, expected " ^ Int.toString ncols)
            else ()
          fun feed i =
            if i >= ncols then ()
            else
              let
                val b = Vector.sub (builders, i)
              in
                if i < nSlices then
                  let
                    val (s, off, len) = Substring.base (Vector.sub (slices, i))
                  in
                    pushCellSlice (matcher, rowIdx, b, s, off, len)
                  end
                else if #allowEmpty matcher then
                  pushBuilderNull b
                else
                  raise Rel.ExecError ("RelIo: missing trailing field for column '"
                                       ^ builderName b ^ "' at row " ^ Int.toString rowIdx);
                feed (i + 1)
              end
        in
          feed 0
        end
      val () = Csv.scanSlices options onRow () text
      val cols = List.tabulate (ncols, fn i => finalizeBuilder (Vector.sub (builders, i)))
    in
      if ncols = 0 then Rel.empty []
      else Rel.fromColumns cols
    end

  fun fromCsvFile {schema : RelCol.any_col list, options : Csv.options} (path : string) : Rel.t =
    let
      val () = checkUniqueSchema schema
      val ncols = List.length schema
      val builders = Vector.fromList (List.map makeBuilder schema)
      val matcher = makeMissingMatcher options
      fun onRow (_ : string vector, rowIdx : int, fields : string vector, ()) : unit =
        let
          val nFields = Vector.length fields
          val () =
            if nFields > ncols then
              raise Csv.CsvError ("RelIo.fromCsvFile: row " ^ Int.toString rowIdx
                                  ^ " has " ^ Int.toString nFields
                                  ^ " fields, expected " ^ Int.toString ncols)
            else ()
          fun feed i =
            if i >= ncols then ()
            else
              let
                val b = Vector.sub (builders, i)
              in
                if i < nFields then
                  let
                    val cell = Vector.sub (fields, i)
                  in
                    pushCellSlice (matcher, rowIdx, b, cell, 0, String.size cell)
                  end
                else if #allowEmpty matcher then
                  pushBuilderNull b
                else
                  raise Rel.ExecError ("RelIo: missing trailing field for column '"
                                       ^ builderName b ^ "' at row " ^ Int.toString rowIdx);
                feed (i + 1)
              end
        in
          feed 0
        end
      val () = Csv.foldFile options onRow () path
      val cols = List.tabulate (ncols, fn i => finalizeBuilder (Vector.sub (builders, i)))
    in
      if ncols = 0 then Rel.empty []
      else Rel.fromColumns cols
    end

  fun inferredColToAny ({name, colType, ...} : Csv.inferred_col) : RelCol.any_col =
    case colType of
      Csv.TInt => RelCol.any (RelCol.int name)
    | Csv.TInt64 => RelCol.any (RelCol.int64 name)
    | Csv.TReal => RelCol.any (RelCol.real name)
    | Csv.TBool => RelCol.any (RelCol.bool name)
    | Csv.TDate => RelCol.any (RelCol.date name)
    | Csv.TString => RelCol.any (RelCol.string name)

  fun fromCsvInfer {options : Csv.options, sampleRows : int} (text : string) : Rel.t =
    let
      val inferred = Csv.inferSchema {options = options, sampleRows = sampleRows} text
      val schema = List.map inferredColToAny inferred
    in
      if List.null schema then Rel.empty []
      else fromCsvString {schema = schema, options = options} text
    end

  fun csvOptionsToConfig (opts : Csv.options) : CsvConfig.config = {
    delim = #delim opts,
    quote = #quote opts,
    hasHeader = #hasHeader opts,
    trimWhitespace = #trimWhitespace opts,
    missingTokens = #missingTokens opts,
    limits = {
      maxRows = #maxRows opts,
      maxFields = #maxFields opts,
      maxCellBytes = #maxCellBytes opts,
      maxInputBytes = #maxInputBytes CsvConfig.defaultLimits
    }
  }

  fun fromCsvFileInfer {options : Csv.options, sampleRows : int} (path : string) : Rel.t =
    if sampleRows < 0 then
      raise Csv.CsvError "Csv.inferSchema: sampleRows must be non-negative"
    else
      let
        val cfg = csvOptionsToConfig options
        val src = ByteSource.fromFile path
        val (hdrsOpt, rowsRev) =
          let
            val reader = CsvStream.fromSource cfg src
              handle CsvPos.CsvError {message, ...} => raise Csv.CsvError message
            fun pull (hdrOpt, count, acc) =
              if count >= sampleRows then (hdrOpt, acc)
              else
                case (CsvStream.next reader handle CsvPos.CsvError {message, ...} => raise Csv.CsvError message) of
                  CsvStream.EndOfStream => (hdrOpt, acc)
                | CsvStream.Header hv => pull (SOME hv, count, acc)
                | CsvStream.Row (_, fields) => pull (hdrOpt, count + 1, fields :: acc)
            fun pullHeader () =
              case (CsvStream.next reader handle CsvPos.CsvError {message, ...} => raise Csv.CsvError message) of
                CsvStream.EndOfStream => (NONE, [])
              | CsvStream.Header hv => (SOME hv, [])
              | CsvStream.Row (_, fields) => (NONE, [fields])
            val res =
              if sampleRows = 0 then
                if #hasHeader options then pullHeader () else (NONE, [])
              else pull (NONE, 0, [])
          in
            ByteSource.close src;
            res
          end
          handle ex => (ByteSource.close src handle _ => (); raise ex)
        val inferred =
          case (hdrsOpt, rowsRev) of
            (NONE, []) => []
          | _ =>
              let
                val tbl : Csv.table = {
                  headers = Option.getOpt (hdrsOpt, Vector.fromList []),
                  rows = Vector.fromList (List.rev rowsRev)
                }
                val sampleText = Csv.toString options tbl
              in
                Csv.inferSchema {options = options, sampleRows = sampleRows} sampleText
              end
        val schema = List.map inferredColToAny inferred
      in
        if List.null schema then Rel.empty []
        else fromCsvFile {schema = schema, options = options} path
      end

  fun smlNumToAscii (s : string) : string =
    if CharVector.exists (fn c => c = #"~") s then
      String.map (fn #"~" => #"-" | c => c) s
    else s

  fun toCsvTable (opts : Csv.options) (r : Rel.t) : Csv.table =
    let
      val cols = RelInternal.colVecOf r
      val nr = Rel.nrows r
      val nc = Vector.length cols
      val headers = Vector.tabulate (nc, fn j => RelCol.dataName (Vector.sub (cols, j)))
      val isSmlNum =
        Vector.tabulate (nc, fn j =>
          case RelCol.dataKind (Vector.sub (cols, j)) of
            RelCol.KInt => true
          | RelCol.KInt64 => true
          | RelCol.KReal => true
          | _ => false)
      val missingTok =
        case #missingTokens opts of
          [] => ""
        | tok :: rest => if tok = "" orelse List.exists (fn t => t = "") rest then "" else tok
      val rows =
        Vector.tabulate (nr, fn i =>
          Vector.tabulate (nc, fn j =>
            case RelCol.showOptAt (Vector.sub (cols, j), i) of
              NONE => missingTok
            | SOME s => if Vector.sub (isSmlNum, j) then smlNumToAscii s else s))
    in
      {headers = headers, rows = rows}
    end

  fun toCsvString (opts : Csv.options) (r : Rel.t) : string =
    Csv.toString opts (toCsvTable opts r)

  fun toCsvFile (opts : Csv.options) (path : string) (r : Rel.t) : unit =
    Csv.toFile opts path (toCsvTable opts r)

  (* ---- JSON & NDJSON ---- *)

  fun pushJsonCell (rowIdx : int, b : col_builder, vOpt : Json.value option) : unit =
    let
      fun badVal msg =
        raise Rel.ExecError ("RelIo: " ^ msg ^ " in column '" ^ builderName b
                             ^ "' at row " ^ Int.toString rowIdx)
    in
      case vOpt of
        NONE => pushBuilderNull b
      | SOME Json.Null => pushBuilderNull b
      | SOME v =>
          (case b of
             BInt {arr, len, bm, nulls, ...} =>
               (case Json.toInt v of
                  SOME x => pushIntVal (arr, len, bm, x)
                | NONE => badVal "expected JSON integer")
           | BInt64 {arr, len, bm, nulls, ...} =>
               (case Json.toIntInf v of
                  SOME big =>
                    (pushInt64Val (arr, len, bm, Int64.fromLarge big)
                     handle Overflow => badVal "Int64 overflow")
                | NONE => badVal "expected JSON int64")
           | BReal {arr, len, bm, nulls, ...} =>
               (case Json.toReal v of
                  SOME x => pushRealVal (arr, len, bm, x)
                | NONE => badVal "expected JSON number")
           | BBool {bytes, rowCap, len, bm, nulls, ...} =>
               (case Json.toBool v of
                  SOME x => pushBoolVal (bytes, rowCap, len, bm, x)
                | NONE => badVal "expected JSON boolean")
           | BString {store, len, bm, nulls, ...} =>
               (case Json.toStringVal v of
                  SOME s => pushStringSlice (store, len, bm, s, 0, String.size s)
                | NONE => badVal "expected JSON string")
           | BDate {arr, len, bm, nulls, ...} =>
               (case Json.toStringVal v of
                  SOME s =>
                    (case parseDateSlice (s, 0, String.size s) of
                       SOME rd => pushIntVal (arr, len, bm, rd)
                     | NONE => badVal ("invalid ISO date '" ^ s ^ "'"))
                | NONE => badVal "expected ISO date string")
           | BInstant {arr, len, bm, nulls, ...} =>
               (case Json.toStringVal v of
                  SOME s =>
                    (case parseInstantString s of
                       SOME inst => pushGenericVal (arr, DateTime.unixEpochInstant, len, bm, inst)
                     | NONE => badVal ("invalid RFC 3339 instant '" ^ s ^ "'"))
                | NONE => badVal "expected RFC 3339 instant string")
           | BRational {arr, len, bm, nulls, ...} =>
               (case v of
                  Json.String s =>
                    (case Rational.fromString s of
                       SOME q => pushGenericVal (arr, Rational.zero, len, bm, q)
                     | NONE => badVal ("invalid rational '" ^ s ^ "'"))
                | Json.Number s =>
                    (case Rational.fromString s of
                       SOME q => pushGenericVal (arr, Rational.zero, len, bm, q)
                     | NONE => badVal ("invalid rational '" ^ s ^ "'"))
                | _ => badVal "expected JSON string or number for rational"))
    end

  fun ingestJsonObjects (schema : RelCol.any_col list, objs : Json.value list) : Rel.t =
    let
      val () = checkUniqueSchema schema
      val ncols = List.length schema
      val builders = Vector.fromList (List.map makeBuilder schema)
      val colIndex : int StringTable.table = StringTable.new (ncols * 2 + 4)
      val () =
        let
          fun idxLoop i =
            if i >= ncols then ()
            else (StringTable.insert (colIndex, builderName (Vector.sub (builders, i)), i);
                  idxLoop (i + 1))
        in
          idxLoop 0
        end
      val seenRow = Array.array (ncols, ~1)
      val rowVals = Array.array (ncols, NONE : Json.value option)
      fun processRow (rowIdx : int, obj : Json.value) : unit =
        case obj of
          Json.Object kvs =>
            let
              val () =
                List.app (fn (k, v) =>
                  case StringTable.find (colIndex, k) of
                    NONE => ()
                  | SOME j =>
                      (Array.update (seenRow, j, rowIdx);
                       Array.update (rowVals, j, SOME v))) kvs
              fun emit j =
                if j >= ncols then ()
                else
                  let
                    val vOpt =
                      if Array.sub (seenRow, j) = rowIdx then Array.sub (rowVals, j)
                      else NONE
                  in
                    pushJsonCell (rowIdx, Vector.sub (builders, j), vOpt);
                    emit (j + 1)
                  end
            in
              emit 0
            end
        | _ =>
            raise Rel.ExecError ("RelIo: expected JSON object at row " ^ Int.toString rowIdx)
      fun loop (_, []) = ()
        | loop (i, x :: rest) = (processRow (i, x); loop (i + 1, rest))
    in
      loop (0, objs);
      if ncols = 0 then Rel.empty []
      else Rel.fromColumns (List.tabulate (ncols, fn i => finalizeBuilder (Vector.sub (builders, i))))
    end

  fun fromJson (schema : RelCol.any_col list) (v : Json.value) : Rel.t =
    case v of
      Json.Array objs => ingestJsonObjects (schema, objs)
    | _ => raise Rel.ExecError "RelIo.fromJson: expected JSON array of objects"

  fun fromJsonString (schema : RelCol.any_col list) (text : string) : Rel.t =
    fromJson schema (Json.decode text)

  fun fromNdjson (schema : RelCol.any_col list) (text : string) : Rel.t =
    ingestJsonObjects (schema, Json.parseLines JsonConfig.default text)

  fun realToJsonNumber (x : real) : Json.value =
    if not (Real.isFinite x) then Json.Null
    else if Real.== (x, 0.0) then Json.Number "0.0"
    else
      let
        val raw = String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)
        val n = String.size raw
        val normalized =
          if n > 0 andalso String.sub (raw, n - 1) = #"." then raw ^ "0"
          else raw
      in
        Json.Number normalized
      end

  fun colCellToJson (d : RelCol.col_data, i : int) : Json.value =
    if RelCol.isNullAt (d, i) then Json.Null
    else
      case #repr (RelColInternal.inspect d) of
        RelColInternal.RInt v => Json.int (Vector.sub (v, i))
      | RelColInternal.RInt64 v => Json.intInf (Int64.toLarge (Int64Vector.sub (v, i)))
      | RelColInternal.RReal v => realToJsonNumber (RealVector.sub (v, i))
      | RelColInternal.RBool v => Json.Bool (RelColInternal.bitTest (v, i))
      | RelColInternal.RStrFlat v => Json.String (Vector.sub (v, i))
      | RelColInternal.RStrDict {dict, codes} => Json.String (Vector.sub (dict, Vector.sub (codes, i)))
      | RelColInternal.RDate v =>
          Json.String (CalendarFormat.toIsoDate (CivilDate.fromRataDie (Vector.sub (v, i))))
      | RelColInternal.RInstant v =>
          Json.String (CalendarFormat.toRfc3339Utc (Vector.sub (v, i)))
      | RelColInternal.RRational v =>
          Json.String (Rational.toString (Vector.sub (v, i)))
      | RelColInternal.RCustom _ =>
          Json.String (RelCol.showAt (d, i))
      | RelColInternal.RAllNull => Json.Null

  fun toJsonRows (r : Rel.t) : Json.value list =
    let
      val cols = RelInternal.colVecOf r
      val nr = Rel.nrows r
      val nc = Vector.length cols
      fun rowObj i =
        Json.Object
          (List.tabulate (nc, fn j =>
            let val d = Vector.sub (cols, j)
            in (RelCol.dataName d, colCellToJson (d, i)) end))
    in
      List.tabulate (nr, rowObj)
    end

  fun toJson (r : Rel.t) : Json.value =
    Json.Array (toJsonRows r)

  fun toJsonString (r : Rel.t) : string =
    Json.encode (toJson r)

  fun toNdjson (r : Rel.t) : string =
    Json.encodeLines (toJsonRows r)
end
