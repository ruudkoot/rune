(* Pure-SML BLAS Levels 1-3 across `F64`, `F32`, `F16`, `BF16`, `C128`, `C64`
   (plus generic ring BLAS for `IntInf`/`Rational`/boxed rings), cache-blocked
   GEMM/TRSM micro-kernels, batched 3D+ `matmul`/`bmm`, and pluggable
   `BLAS_BACKEND` hooks.

   Implements: BLAS *)
structure Blas :> BLAS =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal

  datatype trans = NoTrans | Trans | ConjTrans
  datatype uplo = Upper | Lower
  datatype side = Left | Right
  datatype diag = NonUnit | UnitDiag

  type f64_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : real, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : real, c : RealArray.array, cOff : int, ldc : int
  }

  type c128_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : TensorDtype.complex128, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : TensorDtype.complex128, c : RealArray.array, cOff : int, ldc : int
  }

  type f32_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : Real32.real, a : Word8Vector.vector, aOff : int, lda : int,
    b : Word8Vector.vector, bOff : int, ldb : int,
    beta : Real32.real, c : Word8Array.array, cOff : int, ldc : int
  }

  type c64_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : TensorDtype.complex64, a : Word8Vector.vector, aOff : int, lda : int,
    b : Word8Vector.vector, bOff : int, ldb : int,
    beta : TensorDtype.complex64, c : Word8Array.array, cOff : int, ldc : int
  }

  type backend = {
    name : string,
    minFlops : IntInf.int,
    dgemm : (f64_gemm_args -> unit) option,
    sgemm : (f32_gemm_args -> unit) option,
    zgemm : (c128_gemm_args -> unit) option,
    cgemm : (c64_gemm_args -> unit) option
  }

  val pureBackend : backend = {
    name = "pure-sml",
    minFlops = IntInf.fromInt 0,
    dgemm = NONE,
    sgemm = NONE,
    zgemm = NONE,
    cgemm = NONE
  }

  val activeBackend : backend ref = ref pureBackend

  fun transToInt NoTrans = I.gemmNoTrans
    | transToInt Trans = I.gemmTrans
    | transToInt ConjTrans = I.gemmConjTrans

  fun intToTrans 0 = NoTrans
    | intToTrans 1 = Trans
    | intToTrans _ = ConjTrans

  fun makeDgemmHook (b : backend) : (I.dgemm_hook_args -> bool) option =
    case #dgemm b of
      NONE => NONE
    | SOME cb =>
        SOME (fn {transA, transB, m, n, k, alpha, a, aOff, lda, b = bVec, bOff, ldb, beta, c, cOff, ldc} =>
          let
            val flops = IntInf.* (IntInf.fromInt 2,
              IntInf.* (IntInf.fromInt m, IntInf.* (IntInf.fromInt n, IntInf.fromInt k)))
          in
            if m > 0 andalso n > 0 andalso k > 0 andalso IntInf.>= (flops, #minFlops b) then
              (cb {
                transA = intToTrans transA,
                transB = intToTrans transB,
                m = m, n = n, k = k,
                alpha = alpha, a = a, aOff = aOff, lda = lda,
                b = bVec, bOff = bOff, ldb = ldb,
                beta = beta, c = c, cOff = cOff, ldc = ldc
              }; true)
            else false
          end)

  fun currentBackend () : backend = !activeBackend
  fun registerBackend (b : backend) : unit =
    (activeBackend := b;
     I.dgemmHook := makeDgemmHook b)

  fun withBackend (b : backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeBackend
      val prevHook = !I.dgemmHook
      val () = activeBackend := b
      val () = I.dgemmHook := makeDgemmHook b
      val res = f () handle ex => (activeBackend := prev; I.dgemmHook := prevHook; raise ex)
    in
      activeBackend := prev;
      I.dgemmHook := prevHook;
      res
    end

  (* ---- Common Helpers ---- *)

  fun checkSameDtype (opName : string, a : 'a Tensor.t, b : 'b Tensor.t) : unit =
    if I.sameId (I.dtypeId a, I.dtypeId b) then ()
    else TensorError.fail (TensorError.DtypeMismatch,
           opName ^ ": dtype mismatch (" ^ TensorDtype.idName (I.dtypeId a) ^ " vs "
           ^ TensorDtype.idName (I.dtypeId b) ^ ")")

  fun checkSameDtypeMut (opName : string, a : 'a Tensor.t, m : 'b Tensor.Mut.t) : unit =
    if I.sameId (I.dtypeId a, D.id (I.mutDtype m)) then ()
    else TensorError.fail (TensorError.DtypeMismatch,
           opName ^ ": dtype mismatch (" ^ TensorDtype.idName (I.dtypeId a) ^ " vs "
           ^ D.name (I.mutDtype m) ^ ")")

  fun checkRank2 (opName : string, name : string, t : 'a Tensor.t) : int * int =
    case I.shape t of
      [r, c] => (r, c)
    | _ => TensorError.fail (TensorError.ShapeMismatch,
             opName ^ ": expected 2-D matrix for " ^ name ^ ", got rank " ^ Int.toString (I.rank t))

  fun checkRank1 (opName : string, name : string, t : 'a Tensor.t) : int =
    case I.shape t of
      [n] => n
    | _ => TensorError.fail (TensorError.ShapeMismatch,
             opName ^ ": expected 1-D vector for " ^ name ^ ", got rank " ^ Int.toString (I.rank t))

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun c128Conj ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 = {re = re, im = ~im}
  fun c64Conj ({re, im} : TensorDtype.complex64) : TensorDtype.complex64 = {re = re, im = Real32.~ im}

  fun cHypot (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
    in
      if not (Real.isFinite aa) orelse not (Real.isFinite bb) then
        if Real.isNan aa orelse Real.isNan bb then 0.0 / 0.0 else Real.posInf
      else if aa < bb then
        if Real.== (bb, 0.0) then 0.0 else let val r = aa / bb in bb * Math.sqrt (1.0 + r * r) end
      else
        if Real.== (aa, 0.0) then 0.0 else let val r = bb / aa in aa * Math.sqrt (1.0 + r * r) end
    end

  fun isScalarZero (dt : 'a TensorDtype.dtype, rops : 'a TensorDtype.ring_ops, v : 'a) : bool =
    case D.id dt of
      D.F64 => (case D.toRealOpt dt of SOME f => Real.== (f v, 0.0) | NONE => false)
    | D.F32 => (case D.toRealOpt dt of SOME f => Real.== (f v, 0.0) | NONE => false)
    | D.F16 => (case D.toRealOpt dt of SOME f => Real.== (f v, 0.0) | NONE => false)
    | D.BF16 => (case D.toRealOpt dt of SOME f => Real.== (f v, 0.0) | NONE => false)
    | D.C128 => (case D.toC128Opt dt of SOME f => let val {re, im} = f v in Real.== (re, 0.0) andalso Real.== (im, 0.0) end | NONE => false)
    | D.C64 => (case D.toC128Opt dt of SOME f => let val {re, im} = f v in Real.== (re, 0.0) andalso Real.== (im, 0.0) end | NONE => false)
    | _ => #eq rops (v, #zero rops)

  fun forEachIdx (shp : int list, str : int list, off : int, f : int -> unit) : unit =
    case (shp, str) of
      ([], _) => f off
    | ([d], [s]) =>
        let fun lp i = if i >= d then () else (f (off + i * s); lp (i + 1))
        in lp 0 end
    | (d :: ds, s :: ss) =>
        let fun lp i = if i >= d then () else (forEachIdx (ds, ss, off + i * s, f); lp (i + 1))
        in lp 0 end
    | _ => ()

  fun getRingOps (opName : string, dt : 'a TensorDtype.dtype) : 'a TensorDtype.ring_ops =
    case D.ringOps dt of
      SOME r => r
    | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                opName ^ ": dtype " ^ D.name dt ^ " does not support ring arithmetic")

  fun getFieldOps (opName : string, dt : 'a TensorDtype.dtype) : 'a TensorDtype.field_ops =
    case D.fieldOps dt of
      SOME f => f
    | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                opName ^ ": dtype " ^ D.name dt ^ " does not support field division")

  fun getF64Vec (x : 'a Tensor.t) : RealVector.vector =
    case I.store x of D.SReal64 v => v | _ => RealVector.fromList []

  fun getF64Arr (m : 'a Tensor.Mut.t) : RealArray.array =
    case I.mutStore m of D.MReal64 a => a | _ => RealArray.fromList []

  fun getBytesVec (x : 'a Tensor.t) : Word8Vector.vector =
    case I.store x of D.SBytes v => v | _ => Word8Vector.fromList []

  fun getBytesArr (m : 'a Tensor.Mut.t) : Word8Array.array =
    case I.mutStore m of D.MBytes a => a | _ => Word8Array.fromList []

  (* ---- Cache-Blocked Pure-SML GEMM Micro-Kernels ---- *)

  val mcBlock : int = I.mcBlock
  val kcBlock : int = I.kcBlock
  val ncBlock : int = I.ncBlock

  (* 1. F64 DGEMM (delegated to shared TensorInternal kernel) *)
  fun pureDgemm (transA : trans, transB : trans,
                 m : int, n : int, k : int,
                 alpha : real,
                 aVec : RealVector.vector, aOff : int, sa0 : int, sa1 : int,
                 bVec : RealVector.vector, bOff : int, sb0 : int, sb1 : int,
                 beta : real,
                 cArr : RealArray.array, cOff : int, sc0 : int, sc1 : int) : unit =
    I.pureDgemm (transToInt transA, transToInt transB, m, n, k, alpha,
      aVec, aOff, sa0, sa1, bVec, bOff, sb0, sb1, beta, cArr, cOff, sc0, sc1)

  (* 2. C128 ZGEMM *)
  fun scaleC128 (cArr : RealArray.array, m : int, n : int, cOff : int, sc0 : int, sc1 : int,
                 {re = br, im = bi} : TensorDtype.complex128) : unit =
    if Real.== (br, 1.0) andalso Real.== (bi, 0.0) then ()
    else if Real.== (br, 0.0) andalso Real.== (bi, 0.0) then
      let
        fun row i =
          if i >= m then ()
          else
            let
              val rb = cOff + i * sc0
              fun col j =
                if j >= n then ()
                else let val p = 2 * (rb + j * sc1)
                     in RealArray.update (cArr, p, 0.0); RealArray.update (cArr, p + 1, 0.0); col (j + 1) end
            in col 0; row (i + 1) end
      in row 0 end
    else
      let
        fun row i =
          if i >= m then ()
          else
            let
              val rb = cOff + i * sc0
              fun col j =
                if j >= n then ()
                else
                  let
                    val p = 2 * (rb + j * sc1)
                    val cr = RealArray.sub (cArr, p)
                    val ci = RealArray.sub (cArr, p + 1)
                  in
                    RealArray.update (cArr, p, br * cr - bi * ci);
                    RealArray.update (cArr, p + 1, br * ci + bi * cr);
                    col (j + 1)
                  end
            in col 0; row (i + 1) end
      in row 0 end

  fun pureZgemm (transA : trans, transB : trans,
                 m : int, n : int, k : int,
                 {re = ar, im = ai} : TensorDtype.complex128,
                 aVec : RealVector.vector, aOff : int, sa0 : int, sa1 : int,
                 bVec : RealVector.vector, bOff : int, sb0 : int, sb1 : int,
                 beta : TensorDtype.complex128,
                 cArr : RealArray.array, cOff : int, sc0 : int, sc1 : int) : unit =
    if m = 0 orelse n = 0 then ()
    else if k = 0 orelse (Real.== (ar, 0.0) andalso Real.== (ai, 0.0)) then
      scaleC128 (cArr, m, n, cOff, sc0, sc1, beta)
    else
      let
        val (rsA, csA, conjA) =
          case transA of
            NoTrans => (sa0, sa1, 1.0)
          | Trans => (sa1, sa0, 1.0)
          | ConjTrans => (sa1, sa0, ~1.0)
        val (rsB, csB, conjB) =
          case transB of
            NoTrans => (sb0, sb1, 1.0)
          | Trans => (sb1, sb0, 1.0)
          | ConjTrans => (sb1, sb0, ~1.0)
        val () = scaleC128 (cArr, m, n, cOff, sc0, sc1, beta)
        val flops = IntInf.* (IntInf.fromInt m, IntInf.* (IntInf.fromInt n, IntInf.fromInt k))
      in
        if IntInf.<= (flops, IntInf.fromInt 256) then
          let
            fun row i =
              if i >= m then ()
              else
                let
                  val ab = aOff + i * rsA
                  val cb = cOff + i * sc0
                  fun col j =
                    if j >= n then ()
                    else
                      let
                        val bb = bOff + j * csB
                        fun dotLoop (p, sr, si) =
                          if p >= k then (sr, si)
                          else
                            let
                              val ap = 2 * (ab + p * csA)
                              val bp = 2 * (bb + p * rsB)
                              val xre = RealVector.sub (aVec, ap)
                              val xim = conjA * RealVector.sub (aVec, ap + 1)
                              val yre = RealVector.sub (bVec, bp)
                              val yim = conjB * RealVector.sub (bVec, bp + 1)
                            in
                              dotLoop (p + 1, sr + (xre * yre - xim * yim), si + (xre * yim + xim * yre))
                            end
                        val (dr, di) = dotLoop (0, 0.0, 0.0)
                        val cp = 2 * (cb + j * sc1)
                        val tr = ar * dr - ai * di
                        val ti = ar * di + ai * dr
                      in
                        RealArray.update (cArr, cp, RealArray.sub (cArr, cp) + tr);
                        RealArray.update (cArr, cp + 1, RealArray.sub (cArr, cp + 1) + ti);
                        col (j + 1)
                      end
                in col 0; row (i + 1) end
          in
            row 0
          end
        else
          let
            (* Blocked 2x2 complex micro-kernel *)
            val packA = RealArray.array (mcBlock * kcBlock * 2, 0.0)
            val packB = RealArray.array (kcBlock * ncBlock * 2, 0.0)

            fun doPackB (pc, kb, jc, nb) =
              let
                fun strip j0 =
                  if j0 >= nb then ()
                  else
                    let
                      val base = (j0 div 2) * (kb * 4)
                      val c0 = jc + j0
                      val c1 = c0 + 1
                      val v1 = c1 < jc + nb
                      fun row p =
                        if p >= kb then ()
                        else
                          let
                            val rb = bOff + (pc + p) * rsB
                            val dp = base + p * 4
                            val p0 = 2 * (rb + c0 * csB)
                          in
                            RealArray.update (packB, dp, RealVector.sub (bVec, p0));
                            RealArray.update (packB, dp + 1, conjB * RealVector.sub (bVec, p0 + 1));
                            if v1 then
                              let val p1 = 2 * (rb + c1 * csB)
                              in
                                RealArray.update (packB, dp + 2, RealVector.sub (bVec, p1));
                                RealArray.update (packB, dp + 3, conjB * RealVector.sub (bVec, p1 + 1))
                              end
                            else
                              (RealArray.update (packB, dp + 2, 0.0);
                               RealArray.update (packB, dp + 3, 0.0));
                            row (p + 1)
                          end
                    in row 0; strip (j0 + 2) end
              in strip 0 end

            fun doPackA (ic, mb, pc, kb) =
              let
                fun strip i0 =
                  if i0 >= mb then ()
                  else
                    let
                      val base = (i0 div 2) * (kb * 4)
                      val r0 = ic + i0
                      val r1 = r0 + 1
                      val v1 = r1 < ic + mb
                      fun col p =
                        if p >= kb then ()
                        else
                          let
                            val cb = aOff + (pc + p) * csA
                            val dp = base + p * 4
                            val p0 = 2 * (r0 * rsA + cb)
                          in
                            RealArray.update (packA, dp, RealVector.sub (aVec, p0));
                            RealArray.update (packA, dp + 1, conjA * RealVector.sub (aVec, p0 + 1));
                            if v1 then
                              let val p1 = 2 * (r1 * rsA + cb)
                              in
                                RealArray.update (packA, dp + 2, RealVector.sub (aVec, p1));
                                RealArray.update (packA, dp + 3, conjA * RealVector.sub (aVec, p1 + 1))
                              end
                            else
                              (RealArray.update (packA, dp + 2, 0.0);
                               RealArray.update (packA, dp + 3, 0.0));
                            col (p + 1)
                          end
                    in col 0; strip (i0 + 2) end
              in strip 0 end

            fun micro2x2 (kb, ap0, bp0, ciBase, mr, nr) =
              let
                fun loop (p, ap, bp, r00, i00, r01, i01, r10, i10, r11, i11) =
                  if p >= kb then (r00, i00, r01, i01, r10, i10, r11, i11)
                  else
                    let
                      val a0r = RealArray.sub (packA, ap)
                      val a0i = RealArray.sub (packA, ap + 1)
                      val a1r = RealArray.sub (packA, ap + 2)
                      val a1i = RealArray.sub (packA, ap + 3)
                      val b0r = RealArray.sub (packB, bp)
                      val b0i = RealArray.sub (packB, bp + 1)
                      val b1r = RealArray.sub (packB, bp + 2)
                      val b1i = RealArray.sub (packB, bp + 3)
                    in
                      loop (p + 1, ap + 4, bp + 4,
                        r00 + (a0r * b0r - a0i * b0i), i00 + (a0r * b0i + a0i * b0r),
                        r01 + (a0r * b1r - a0i * b1i), i01 + (a0r * b1i + a0i * b1r),
                        r10 + (a1r * b0r - a1i * b0i), i10 + (a1r * b0i + a1i * b0r),
                        r11 + (a1r * b1r - a1i * b1i), i11 + (a1r * b1i + a1i * b1r))
                    end
                val (r00, i00, r01, i01, r10, i10, r11, i11) =
                  loop (0, ap0, bp0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                fun upd (ii, jj, dr, di) =
                  let
                    val p = 2 * (ciBase + ii * sc0 + jj * sc1)
                    val tr = ar * dr - ai * di
                    val ti = ar * di + ai * dr
                  in
                    RealArray.update (cArr, p, RealArray.sub (cArr, p) + tr);
                    RealArray.update (cArr, p + 1, RealArray.sub (cArr, p + 1) + ti)
                  end
              in
                if mr > 0 then
                  (if nr > 0 then upd (0, 0, r00, i00) else ();
                   if nr > 1 then upd (0, 1, r01, i01) else ())
                else ();
                if mr > 1 then
                  (if nr > 0 then upd (1, 0, r10, i10) else ();
                   if nr > 1 then upd (1, 1, r11, i11) else ())
                else ()
              end

            fun loopJc jc =
              if jc >= n then ()
              else
                let
                  val nb = Int.min (ncBlock, n - jc)
                  fun loopPc pc =
                    if pc >= k then ()
                    else
                      let
                        val kb = Int.min (kcBlock, k - pc)
                        val () = doPackB (pc, kb, jc, nb)
                        fun loopIc ic =
                          if ic >= m then ()
                          else
                            let
                              val mb = Int.min (mcBlock, m - ic)
                              val () = doPackA (ic, mb, pc, kb)
                              fun loopJ0 j0 =
                                if j0 >= nb then ()
                                else
                                  let
                                    val nr = Int.min (2, nb - j0)
                                    val bp0 = (j0 div 2) * (kb * 4)
                                    fun loopI0 i0 =
                                      if i0 >= mb then ()
                                      else
                                        let
                                          val mr = Int.min (2, mb - i0)
                                          val ap0 = (i0 div 2) * (kb * 4)
                                          val ciBase = cOff + (ic + i0) * sc0 + (jc + j0) * sc1
                                        in
                                          micro2x2 (kb, ap0, bp0, ciBase, mr, nr);
                                          loopI0 (i0 + 2)
                                        end
                                  in loopI0 0; loopJ0 (j0 + 2) end
                            in loopJ0 0; loopIc (ic + mcBlock) end
                      in loopIc 0; loopPc (pc + kcBlock) end
                in loopPc 0; loopJc (jc + ncBlock) end
          in
            loopJc 0
          end
      end

  (* ---- Contiguous Adapter & Backend Dispatch for GEMM ---- *)

  fun matDims (transA : trans, sa : int list, transB : trans, sb : int list)
    : int * int * int =
    let
      val (ra, ca) = case sa of [r, c] => (r, c) | _ => (0, 0)
      val (rb, cb) = case sb of [r, c] => (r, c) | _ => (0, 0)
      val (m, ka) = case transA of NoTrans => (ra, ca) | _ => (ca, ra)
      val (kb, n) = case transB of NoTrans => (rb, cb) | _ => (cb, rb)
    in
      if ka <> kb then
        TensorError.fail (TensorError.ShapeMismatch,
          "gemm inner dimension mismatch: " ^ Int.toString ka ^ " vs " ^ Int.toString kb)
      else (m, n, ka)
    end

  fun isRowContig2D (shp : int list, str : int list) : bool =
    case (shp, str) of
      ([_, c], [s0, s1]) => s1 = 1 andalso s0 >= c
    | _ => false

  fun gemm16Into (toRealBits : Word16.word -> real,
                  fromRealBits : real -> int,
                  transA : trans, transB : trans,
                  m : int, n : int, k : int,
                  alphaR : real,
                  aB : Word8Vector.vector, aOff0 : int, sa0 : int, sa1 : int,
                  bB : Word8Vector.vector, bOff0 : int, sb0 : int, sb1 : int,
                  betaR : real,
                  cB : Word8Array.array, cOff0 : int, sc0 : int, sc1 : int,
                  useBk : bool, dgemmOpt : (f64_gemm_args -> unit) option) : unit =
    if m = 0 orelse n = 0 then ()
    else if (k = 0 orelse Real.== (alphaR, 0.0)) andalso Real.== (betaR, 1.0) then ()
    else
      let
        val cReal = RealArray.array (m * n, 0.0)
        val () =
          if not (Real.== (betaR, 0.0)) then
            let
              fun unpackC i =
                if i >= m then ()
                else
                  let
                    fun col j =
                      if j >= n then ()
                      else
                        let
                          val w = Word16.fromInt (Binary.getU16LEArr (cB, 2 * (cOff0 + i * sc0 + j * sc1)))
                        in
                          RealArray.update (cReal, i * n + j, toRealBits w);
                          col (j + 1)
                        end
                  in col 0; unpackC (i + 1) end
            in unpackC 0 end
          else ()
        val () =
          if k = 0 orelse Real.== (alphaR, 0.0) then
            I.scaleC64 (cReal, m, n, 0, n, 1, betaR)
          else
            let
              val (rsA, csA) = case transA of NoTrans => (sa0, sa1) | _ => (sa1, sa0)
              val (rsB, csB) = case transB of NoTrans => (sb0, sb1) | _ => (sb1, sb0)
              val aReal = RealArray.array (m * k, 0.0)
              val bReal = RealArray.array (k * n, 0.0)
              fun unpackA i =
                if i >= m then ()
                else
                  let
                    fun col p =
                      if p >= k then ()
                      else
                        let
                          val w = Word16.fromInt (Binary.getU16LE (aB, 2 * (aOff0 + i * rsA + p * csA)))
                        in
                          RealArray.update (aReal, i * k + p, toRealBits w);
                          col (p + 1)
                        end
                  in col 0; unpackA (i + 1) end
              fun unpackB p =
                if p >= k then ()
                else
                  let
                    fun col j =
                      if j >= n then ()
                      else
                        let
                          val w = Word16.fromInt (Binary.getU16LE (bB, 2 * (bOff0 + p * rsB + j * csB)))
                        in
                          RealArray.update (bReal, p * n + j, toRealBits w);
                          col (j + 1)
                        end
                  in col 0; unpackB (p + 1) end
              val () = unpackA 0
              val () = unpackB 0
            in
              case (useBk, dgemmOpt) of
                (true, SOME cb) =>
                  cb {
                    transA = NoTrans, transB = NoTrans,
                    m = m, n = n, k = k,
                    alpha = alphaR, a = RealArray.vector aReal, aOff = 0, lda = Int.max (1, k),
                    b = RealArray.vector bReal, bOff = 0, ldb = Int.max (1, n),
                    beta = betaR, c = cReal, cOff = 0, ldc = Int.max (1, n)
                  }
              | _ =>
                  pureDgemm (NoTrans, NoTrans, m, n, k,
                    alphaR, RealArray.vector aReal, 0, k, 1,
                    RealArray.vector bReal, 0, n, 1,
                    betaR, cReal, 0, n, 1)
            end
        fun packC i =
          if i >= m then ()
          else
            let
              fun col j =
                if j >= n then ()
                else
                  let
                    val bits = fromRealBits (RealArray.sub (cReal, i * n + j))
                  in
                    Binary.setU16LE (cB, 2 * (cOff0 + i * sc0 + j * sc1), bits);
                    col (j + 1)
                  end
            in col 0; packC (i + 1) end
      in
        packC 0
      end

  fun gemmInto {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t,
                b : 'a Tensor.t, beta : 'a, c : 'a Tensor.Mut.t} : unit =
    let
      val () = checkSameDtype ("gemmInto", a, b)
      val () = checkSameDtypeMut ("gemmInto", a, c)
      val _ = checkRank2 ("gemmInto", "a", a)
      val _ = checkRank2 ("gemmInto", "b", b)
      val (mc, nc) =
        case I.mutShape c of
          [r, cols] => (r, cols)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "gemmInto: expected 2-D c")
      val (m, n, k) = matDims (transA, I.shape a, transB, I.shape b)
      val () =
        if m <> mc orelse n <> nc then
          TensorError.fail (TensorError.ShapeMismatch,
            "gemmInto: c shape [" ^ Int.toString mc ^ "," ^ Int.toString nc
            ^ "] <> expected [" ^ Int.toString m ^ "," ^ Int.toString n ^ "]")
        else ()
      val dt = I.dtype a
      val id = D.id dt
      val bk = !activeBackend
      val flops = IntInf.* (IntInf.fromInt 2, IntInf.* (IntInf.fromInt m, IntInf.* (IntInf.fromInt n, IntInf.fromInt k)))
      val useBk = IntInf.>= (flops, #minFlops bk) andalso m > 0 andalso n > 0 andalso k > 0
      val (sa0, sa1) = case I.strides a of [x0, x1] => (x0, x1) | _ => (0, 0)
      val (sb0, sb1) = case I.strides b of [x0, x1] => (x0, x1) | _ => (0, 0)
      val (sc0, sc1) = case I.mutStrides c of [x0, x1] => (x0, x1) | _ => (0, 0)
    in
      case id of
        D.F64 =>
          let
            val aF = I.makeRaw {dtype = TensorDtype.f64, shape = I.shape a, strides = I.strides a,
                                offset = I.offset a, size = I.size a, cap = I.cap a, store = I.store a}
            val bF = I.makeRaw {dtype = TensorDtype.f64, shape = I.shape b, strides = I.strides b,
                                offset = I.offset b, size = I.size b, cap = I.cap b, store = I.store b}
            val alphaR = case D.toRealOpt dt of SOME f => f alpha | NONE => 0.0
            val betaR = case D.toRealOpt dt of SOME f => f beta | NONE => 0.0
            val cArr = getF64Arr c
          in
            case (useBk, #dgemm bk) of
              (true, SOME cb) =>
                let
                  val aC = if isRowContig2D (I.shape aF, I.strides aF) then aF else I.contiguous aF
                  val bC = if isRowContig2D (I.shape bF, I.strides bF) then bF else I.contiguous bF
                  val lda = case I.strides aC of [s0, _] => Int.max (1, s0) | _ => 1
                  val ldb = case I.strides bC of [s0, _] => Int.max (1, s0) | _ => 1
                in
                  if isRowContig2D (I.mutShape c, I.mutStrides c) then
                    cb {
                      transA = transA, transB = transB, m = m, n = n, k = k,
                      alpha = alphaR, a = getF64Vec aC, aOff = I.offset aC, lda = lda,
                      b = getF64Vec bC, bOff = I.offset bC, ldb = ldb,
                      beta = betaR, c = cArr, cOff = I.mutOffset c, ldc = Int.max (1, sc0)
                    }
                  else
                    let
                      val tmp = RealArray.array (m * n, 0.0)
                      val () =
                        if not (Real.== (betaR, 0.0)) then
                          let
                            fun cpR i = if i >= m then () else
                              let fun cpC j = if j >= n then () else
                                    (RealArray.update (tmp, i * n + j, RealArray.sub (cArr, I.mutOffset c + i * sc0 + j * sc1));
                                     cpC (j + 1))
                              in cpC 0; cpR (i + 1) end
                          in cpR 0 end
                        else ()
                      val () = cb {
                        transA = transA, transB = transB, m = m, n = n, k = k,
                        alpha = alphaR, a = getF64Vec aC, aOff = I.offset aC, lda = lda,
                        b = getF64Vec bC, bOff = I.offset bC, ldb = ldb,
                        beta = betaR, c = tmp, cOff = 0, ldc = Int.max (1, n)
                      }
                      fun wbR i = if i >= m then () else
                        let fun wbC j = if j >= n then () else
                              (RealArray.update (cArr, I.mutOffset c + i * sc0 + j * sc1, RealArray.sub (tmp, i * n + j));
                               wbC (j + 1))
                        in wbC 0; wbR (i + 1) end
                    in wbR 0 end
                end
            | _ =>
                pureDgemm (transA, transB, m, n, k, alphaR,
                  getF64Vec aF, I.offset aF, sa0, sa1,
                  getF64Vec bF, I.offset bF, sb0, sb1,
                  betaR, cArr, I.mutOffset c, sc0, sc1)
          end
      | D.C128 =>
          let
            val alphaC = case D.toC128Opt dt of SOME f => f alpha | NONE => {re = 0.0, im = 0.0}
            val betaC = case D.toC128Opt dt of SOME f => f beta | NONE => {re = 0.0, im = 0.0}
            val cArr = getF64Arr c
          in
            case (useBk, #zgemm bk) of
              (true, SOME cb) =>
                let
                  val aC = if isRowContig2D (I.shape a, I.strides a) then a else I.contiguous a
                  val bC = if isRowContig2D (I.shape b, I.strides b) then b else I.contiguous b
                  val lda = case I.strides aC of [s0, _] => Int.max (1, s0) | _ => 1
                  val ldb = case I.strides bC of [s0, _] => Int.max (1, s0) | _ => 1
                in
                  if isRowContig2D (I.mutShape c, I.mutStrides c) then
                    cb {
                      transA = transA, transB = transB, m = m, n = n, k = k,
                      alpha = alphaC, a = getF64Vec aC, aOff = I.offset aC, lda = lda,
                      b = getF64Vec bC, bOff = I.offset bC, ldb = ldb,
                      beta = betaC, c = cArr, cOff = I.mutOffset c, ldc = Int.max (1, sc0)
                    }
                  else
                    let
                      val tmp = RealArray.array (2 * m * n, 0.0)
                      val cOff0 = I.mutOffset c
                      val () =
                        if not (Real.== (#re betaC, 0.0) andalso Real.== (#im betaC, 0.0)) then
                          let
                            fun cpR i = if i >= m then () else
                              let fun cpC j = if j >= n then () else
                                    let val srcP = 2 * (cOff0 + i * sc0 + j * sc1)
                                        val dstP = 2 * (i * n + j)
                                    in RealArray.update (tmp, dstP, RealArray.sub (cArr, srcP));
                                       RealArray.update (tmp, dstP + 1, RealArray.sub (cArr, srcP + 1));
                                       cpC (j + 1) end
                              in cpC 0; cpR (i + 1) end
                          in cpR 0 end
                        else ()
                      val () = cb {
                        transA = transA, transB = transB, m = m, n = n, k = k,
                        alpha = alphaC, a = getF64Vec aC, aOff = I.offset aC, lda = lda,
                        b = getF64Vec bC, bOff = I.offset bC, ldb = ldb,
                        beta = betaC, c = tmp, cOff = 0, ldc = Int.max (1, n)
                      }
                      fun wbR i = if i >= m then () else
                        let fun wbC j = if j >= n then () else
                              let val dstP = 2 * (cOff0 + i * sc0 + j * sc1)
                                  val srcP = 2 * (i * n + j)
                              in RealArray.update (cArr, dstP, RealArray.sub (tmp, srcP));
                                 RealArray.update (cArr, dstP + 1, RealArray.sub (tmp, srcP + 1));
                                 wbC (j + 1) end
                        in wbC 0; wbR (i + 1) end
                    in wbR 0 end
                end
            | _ =>
                pureZgemm (transA, transB, m, n, k, alphaC,
                  getF64Vec a, I.offset a, sa0, sa1,
                  getF64Vec b, I.offset b, sb0, sb1,
                  betaC, cArr, I.mutOffset c, sc0, sc1)
          end
      | D.F32 =>
          let
            val alpha32 = r32 (case D.toRealOpt dt of SOME f => f alpha | NONE => 0.0)
            val beta32 = r32 (case D.toRealOpt dt of SOME f => f beta | NONE => 0.0)
            val handledByBackend =
              case (useBk, #sgemm bk) of
                (true, SOME cb) =>
                  let
                    val aC = if isRowContig2D (I.shape a, I.strides a) then a else I.contiguous a
                    val bC = if isRowContig2D (I.shape b, I.strides b) then b else I.contiguous b
                    val lda = case I.strides aC of [s0, _] => Int.max (1, s0) | _ => 1
                    val ldb = case I.strides bC of [s0, _] => Int.max (1, s0) | _ => 1
                    val cBytes = getBytesArr c
                  in
                    if isRowContig2D (I.mutShape c, I.mutStrides c) then
                      (cb {
                         transA = transA, transB = transB, m = m, n = n, k = k,
                         alpha = alpha32, a = getBytesVec aC, aOff = I.offset aC, lda = lda,
                         b = getBytesVec bC, bOff = I.offset bC, ldb = ldb,
                         beta = beta32, c = cBytes, cOff = I.mutOffset c, ldc = Int.max (1, sc0)
                       }; true)
                    else
                      let
                        val tmp = Word8Array.array (4 * m * n, 0w0)
                        val cOff0 = I.mutOffset c
                        val () =
                          if not (Real32.== (beta32, r32 0.0)) then
                            let
                              fun cpR i = if i >= m then () else
                                let fun cpC j = if j >= n then () else
                                      (BinaryFloat.setF32LE (tmp, 4 * (i * n + j),
                                         BinaryFloat.getF32LEArr (cBytes, 4 * (cOff0 + i * sc0 + j * sc1)));
                                       cpC (j + 1))
                                in cpC 0; cpR (i + 1) end
                            in cpR 0 end
                          else ()
                        val () = cb {
                          transA = transA, transB = transB, m = m, n = n, k = k,
                          alpha = alpha32, a = getBytesVec aC, aOff = I.offset aC, lda = lda,
                          b = getBytesVec bC, bOff = I.offset bC, ldb = ldb,
                          beta = beta32, c = tmp, cOff = 0, ldc = Int.max (1, n)
                        }
                        fun wbR i = if i >= m then () else
                          let fun wbC j = if j >= n then () else
                                (BinaryFloat.setF32LE (cBytes, 4 * (cOff0 + i * sc0 + j * sc1),
                                   BinaryFloat.getF32LEArr (tmp, 4 * (i * n + j)));
                                 wbC (j + 1))
                          in wbC 0; wbR (i + 1) end
                      in wbR 0; true end
                  end
              | _ => false
          in
            if handledByBackend then ()
            else if m = 0 orelse n = 0 then ()
            else if k = 0 orelse Real32.== (alpha32, r32 0.0) then
              if Real32.== (beta32, r32 1.0) then ()
              else
                let
                  val cB = getBytesArr c
                  val cOff0 = I.mutOffset c
                  val betaZero = Real32.== (beta32, r32 0.0)
                  val betaR = Real32.toLarge beta32
                  fun row i = if i >= m then () else
                    let fun col j = if j >= n then () else
                          let val bp = 4 * (cOff0 + i * sc0 + j * sc1)
                              val nv = if betaZero then 0.0
                                       else Real32.toLarge (r32 (betaR * BinaryFloat.getF32LEArr (cB, bp)))
                          in BinaryFloat.setF32LE (cB, bp, nv); col (j + 1) end
                    in col 0; row (i + 1) end
                in row 0 end
            else
              let
                val aB = getBytesVec a
                val bB = getBytesVec b
                val cB = getBytesArr c
                val (aOff0, bOff0, cOff0) = (I.offset a, I.offset b, I.mutOffset c)
                val (rsA, csA) = case transA of NoTrans => (sa0, sa1) | _ => (sa1, sa0)
                val (rsB, csB) = case transB of NoTrans => (sb0, sb1) | _ => (sb1, sb0)
                val aReal = RealArray.array (m * k, 0.0)
                val bReal = RealArray.array (k * n, 0.0)
                val cReal = RealArray.array (m * n, 0.0)
                fun unpackA i = if i >= m then () else
                  let fun col p = if p >= k then () else
                        (RealArray.update (aReal, i * k + p, BinaryFloat.getF32LE (aB, 4 * (aOff0 + i * rsA + p * csA)));
                         col (p + 1))
                  in col 0; unpackA (i + 1) end
                fun unpackB p = if p >= k then () else
                  let fun col j = if j >= n then () else
                        (RealArray.update (bReal, p * n + j, BinaryFloat.getF32LE (bB, 4 * (bOff0 + p * rsB + j * csB)));
                         col (j + 1))
                  in col 0; unpackB (p + 1) end
                fun unpackC i = if i >= m then () else
                  let fun col j = if j >= n then () else
                        (RealArray.update (cReal, i * n + j, BinaryFloat.getF32LEArr (cB, 4 * (cOff0 + i * sc0 + j * sc1)));
                         col (j + 1))
                  in col 0; unpackC (i + 1) end
                val () = unpackA 0
                val () = unpackB 0
                val () = if not (Real32.== (beta32, r32 0.0)) then unpackC 0 else ()
                val () = pureDgemm (NoTrans, NoTrans, m, n, k,
                  Real32.toLarge alpha32, RealArray.vector aReal, 0, k, 1,
                  RealArray.vector bReal, 0, n, 1,
                  Real32.toLarge beta32, cReal, 0, n, 1)
                fun packC i = if i >= m then () else
                  let fun col j = if j >= n then () else
                        (BinaryFloat.setF32LE (cB, 4 * (cOff0 + i * sc0 + j * sc1),
                           Real32.toLarge (r32 (RealArray.sub (cReal, i * n + j))));
                         col (j + 1))
                  in col 0; packC (i + 1) end
              in packC 0 end
          end
      | D.C64 =>
          let
            val alphaC = case D.toC128Opt dt of SOME f => f alpha | NONE => {re = 0.0, im = 0.0}
            val betaC = case D.toC128Opt dt of SOME f => f beta | NONE => {re = 0.0, im = 0.0}
            val alpha64 : TensorDtype.complex64 = {re = r32 (#re alphaC), im = r32 (#im alphaC)}
            val beta64 : TensorDtype.complex64 = {re = r32 (#re betaC), im = r32 (#im betaC)}
            val handledByBackend =
              case (useBk, #cgemm bk) of
                (true, SOME cb) =>
                  let
                    val aC = if isRowContig2D (I.shape a, I.strides a) then a else I.contiguous a
                    val bC = if isRowContig2D (I.shape b, I.strides b) then b else I.contiguous b
                    val lda = case I.strides aC of [s0, _] => Int.max (1, s0) | _ => 1
                    val ldb = case I.strides bC of [s0, _] => Int.max (1, s0) | _ => 1
                    val cBytes = getBytesArr c
                  in
                    if isRowContig2D (I.mutShape c, I.mutStrides c) then
                      (cb {
                         transA = transA, transB = transB, m = m, n = n, k = k,
                         alpha = alpha64, a = getBytesVec aC, aOff = I.offset aC, lda = lda,
                         b = getBytesVec bC, bOff = I.offset bC, ldb = ldb,
                         beta = beta64, c = cBytes, cOff = I.mutOffset c, ldc = Int.max (1, sc0)
                       }; true)
                    else
                      let
                        val tmp = Word8Array.array (8 * m * n, 0w0)
                        val cOff0 = I.mutOffset c
                        val () =
                          if not (Real32.== (#re beta64, r32 0.0) andalso Real32.== (#im beta64, r32 0.0)) then
                            let
                              fun cpR i = if i >= m then () else
                                let fun cpC j = if j >= n then () else
                                      let val sp = 8 * (cOff0 + i * sc0 + j * sc1)
                                          val dp = 8 * (i * n + j)
                                      in BinaryFloat.setF32LE (tmp, dp, BinaryFloat.getF32LEArr (cBytes, sp));
                                         BinaryFloat.setF32LE (tmp, dp + 4, BinaryFloat.getF32LEArr (cBytes, sp + 4));
                                         cpC (j + 1) end
                                in cpC 0; cpR (i + 1) end
                            in cpR 0 end
                          else ()
                        val () = cb {
                          transA = transA, transB = transB, m = m, n = n, k = k,
                          alpha = alpha64, a = getBytesVec aC, aOff = I.offset aC, lda = lda,
                          b = getBytesVec bC, bOff = I.offset bC, ldb = ldb,
                          beta = beta64, c = tmp, cOff = 0, ldc = Int.max (1, n)
                        }
                        fun wbR i = if i >= m then () else
                          let fun wbC j = if j >= n then () else
                                let val dp = 8 * (cOff0 + i * sc0 + j * sc1)
                                    val sp = 8 * (i * n + j)
                                in BinaryFloat.setF32LE (cBytes, dp, BinaryFloat.getF32LEArr (tmp, sp));
                                   BinaryFloat.setF32LE (cBytes, dp + 4, BinaryFloat.getF32LEArr (tmp, sp + 4));
                                   wbC (j + 1) end
                          in wbC 0; wbR (i + 1) end
                      in wbR 0; true end
                  end
              | _ => false
          in
            if handledByBackend then ()
            else if m = 0 orelse n = 0 then ()
            else if k = 0 orelse (Real.== (#re alphaC, 0.0) andalso Real.== (#im alphaC, 0.0)) then
              if Real.== (#re betaC, 1.0) andalso Real.== (#im betaC, 0.0) then ()
              else
                let
                  val cB = getBytesArr c
                  val cOff0 = I.mutOffset c
                  val betaZero = Real.== (#re betaC, 0.0) andalso Real.== (#im betaC, 0.0)
                  val br = #re betaC
                  val bi = #im betaC
                  fun row i = if i >= m then () else
                    let fun col j = if j >= n then () else
                          let val bp = 8 * (cOff0 + i * sc0 + j * sc1)
                          in
                            if betaZero then
                              (BinaryFloat.setF32LE (cB, bp, 0.0);
                               BinaryFloat.setF32LE (cB, bp + 4, 0.0))
                            else
                              let
                                val cr = BinaryFloat.getF32LEArr (cB, bp)
                                val ci = BinaryFloat.getF32LEArr (cB, bp + 4)
                              in
                                BinaryFloat.setF32LE (cB, bp, Real32.toLarge (r32 (br * cr - bi * ci)));
                                BinaryFloat.setF32LE (cB, bp + 4, Real32.toLarge (r32 (br * ci + bi * cr)))
                              end;
                            col (j + 1)
                          end
                    in col 0; row (i + 1) end
                in row 0 end
            else
              let
                val aB = getBytesVec a
                val bB = getBytesVec b
                val cB = getBytesArr c
                val (aOff0, bOff0, cOff0) = (I.offset a, I.offset b, I.mutOffset c)
                val (rsA, csA, cA) = case transA of NoTrans => (sa0, sa1, 1.0) | Trans => (sa1, sa0, 1.0) | ConjTrans => (sa1, sa0, ~1.0)
                val (rsB, csB, cB') = case transB of NoTrans => (sb0, sb1, 1.0) | Trans => (sb1, sb0, 1.0) | ConjTrans => (sb1, sb0, ~1.0)
                val aReal = RealArray.array (2 * m * k, 0.0)
                val bReal = RealArray.array (2 * k * n, 0.0)
                val cReal = RealArray.array (2 * m * n, 0.0)
                fun unpackA i = if i >= m then () else
                  let fun col p = if p >= k then () else
                        let val sp = 8 * (aOff0 + i * rsA + p * csA)
                            val dp = 2 * (i * k + p)
                        in RealArray.update (aReal, dp, BinaryFloat.getF32LE (aB, sp));
                           RealArray.update (aReal, dp + 1, cA * BinaryFloat.getF32LE (aB, sp + 4));
                           col (p + 1) end
                  in col 0; unpackA (i + 1) end
                fun unpackB p = if p >= k then () else
                  let fun col j = if j >= n then () else
                        let val sp = 8 * (bOff0 + p * rsB + j * csB)
                            val dp = 2 * (p * n + j)
                        in RealArray.update (bReal, dp, BinaryFloat.getF32LE (bB, sp));
                           RealArray.update (bReal, dp + 1, cB' * BinaryFloat.getF32LE (bB, sp + 4));
                           col (j + 1) end
                  in col 0; unpackB (p + 1) end
                fun unpackC i = if i >= m then () else
                  let fun col j = if j >= n then () else
                        let val sp = 8 * (cOff0 + i * sc0 + j * sc1)
                            val dp = 2 * (i * n + j)
                        in RealArray.update (cReal, dp, BinaryFloat.getF32LEArr (cB, sp));
                           RealArray.update (cReal, dp + 1, BinaryFloat.getF32LEArr (cB, sp + 4));
                           col (j + 1) end
                  in col 0; unpackC (i + 1) end
                val () = unpackA 0
                val () = unpackB 0
                val () = if not (Real.== (#re betaC, 0.0) andalso Real.== (#im betaC, 0.0)) then unpackC 0 else ()
                val () = pureZgemm (NoTrans, NoTrans, m, n, k,
                  alphaC, RealArray.vector aReal, 0, k, 1,
                  RealArray.vector bReal, 0, n, 1,
                  betaC, cReal, 0, n, 1)
                fun packC i = if i >= m then () else
                  let fun col j = if j >= n then () else
                        let val dp = 8 * (cOff0 + i * sc0 + j * sc1)
                            val sp = 2 * (i * n + j)
                        in BinaryFloat.setF32LE (cB, dp, Real32.toLarge (r32 (RealArray.sub (cReal, sp))));
                           BinaryFloat.setF32LE (cB, dp + 4, Real32.toLarge (r32 (RealArray.sub (cReal, sp + 1))));
                           col (j + 1) end
                  in col 0; packC (i + 1) end
              in packC 0 end
          end
      | D.F16 =>
          let
            val alphaR = case D.toRealOpt dt of SOME f => f alpha | NONE => 0.0
            val betaR = case D.toRealOpt dt of SOME f => f beta | NONE => 0.0
          in
            gemm16Into (
              fn w => TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits w),
              fn r => Word16.toInt (TensorDtype.Float16.toBits (TensorDtype.Float16.fromReal r)),
              transA, transB, m, n, k, alphaR,
              getBytesVec a, I.offset a, sa0, sa1,
              getBytesVec b, I.offset b, sb0, sb1,
              betaR, getBytesArr c, I.mutOffset c, sc0, sc1,
              useBk, #dgemm bk)
          end
      | D.BF16 =>
          let
            val alphaR = case D.toRealOpt dt of SOME f => f alpha | NONE => 0.0
            val betaR = case D.toRealOpt dt of SOME f => f beta | NONE => 0.0
          in
            gemm16Into (
              fn w => TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits w),
              fn r => Word16.toInt (TensorDtype.BFloat16.toBits (TensorDtype.BFloat16.fromReal r)),
              transA, transB, m, n, k, alphaR,
              getBytesVec a, I.offset a, sa0, sa1,
              getBytesVec b, I.offset b, sb0, sb1,
              betaR, getBytesArr c, I.mutOffset c, sc0, sc1,
              useBk, #dgemm bk)
          end
      | _ =>
          (* Generic ring GEMM (IntInf, Rational, boxed rings, I64..U8) *)
          let
            val rops = getRingOps ("gemmInto", dt)
            val addOp = #add rops
            val mulOp = #mul rops
            val z0 = #zero rops
            val stA = I.store a
            val stB = I.store b
            val ms = I.mutStore c
            val (aOff0, bOff0, cOff0) = (I.offset a, I.offset b, I.mutOffset c)
            val (rsA, csA) = case transA of NoTrans => (sa0, sa1) | _ => (sa1, sa0)
            val (rsB, csB) = case transB of NoTrans => (sb0, sb1) | _ => (sb1, sb0)
            val alphaZero = #eq rops (alpha, z0)
            val betaZero = #eq rops (beta, z0)
            fun row i =
              if i >= m then ()
              else
                let
                  fun col j =
                    if j >= n then ()
                    else
                      let
                        val prodVal =
                          if alphaZero orelse k = 0 then z0
                          else
                            let
                              fun dotLoop (p, acc) =
                                if p >= k then acc
                                else
                                  let
                                    val av = D.subVec dt (stA, aOff0 + i * rsA + p * csA)
                                    val bv = D.subVec dt (stB, bOff0 + p * rsB + j * csB)
                                  in
                                    dotLoop (p + 1, addOp (acc, mulOp (av, bv)))
                                  end
                            in mulOp (alpha, dotLoop (0, z0)) end
                        val cp = cOff0 + i * sc0 + j * sc1
                        val newVal =
                          if betaZero then prodVal
                          else addOp (prodVal, mulOp (beta, D.subArr dt (ms, cp)))
                      in
                        D.updateArr dt (ms, cp, newVal);
                        col (j + 1)
                      end
                in col 0; row (i + 1) end
          in
            row 0
          end
    end

  fun gemm {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t,
            b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} : 'a Tensor.t =
    let
      val () = checkSameDtype ("gemm", a, b)
      val _ = checkRank2 ("gemm", "a", a)
      val _ = checkRank2 ("gemm", "b", b)
      val (m, n, _) = matDims (transA, I.shape a, transB, I.shape b)
      val dt = I.dtype a
      val cm =
        case c of
          NONE => I.mutZeros dt [m, n]
        | SOME c0 =>
            let
              val () = checkSameDtype ("gemm", a, c0)
              val (mc, nc) = checkRank2 ("gemm", "c", c0)
              val () =
                if mc <> m orelse nc <> n then
                  TensorError.fail (TensorError.ShapeMismatch,
                    "gemm: c shape mismatch")
                else ()
            in
              I.mutThaw c0
            end
      val () = gemmInto {transA = transA, transB = transB, alpha = alpha, a = a, b = b, beta = beta, c = cm}
    in
      I.mutFreeze cm
    end

  (* ---- High-Level Matmul, BMM, MV, DOT, VDOT ---- *)

  fun matmul (a0 : 'a Tensor.t, b0 : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("matmul", a0, b0)
      val dt = I.dtype a0
      val rops = getRingOps ("matmul", dt)
      val ra = I.rank a0
      val rb = I.rank b0
      val () =
        if ra = 0 orelse rb = 0 then
          TensorError.fail (TensorError.ShapeMismatch, "matmul does not accept 0-D scalar tensors")
        else ()
      val prepA = ra = 1
      val appB = rb = 1
      val a1 = if prepA then I.unsqueeze (a0, 0) else a0
      val b1 = if appB then I.unsqueeze (b0, 1) else b0
      val sa = I.shape a1
      val sb = I.shape b1
      val r1 = List.length sa
      val r2 = List.length sb
      val m = List.nth (sa, r1 - 2)
      val ka = List.nth (sa, r1 - 1)
      val kb = List.nth (sb, r2 - 2)
      val n = List.nth (sb, r2 - 1)
      val () =
        if ka <> kb then
          TensorError.fail (TensorError.ShapeMismatch,
            "matmul inner dimension mismatch: " ^ Int.toString ka ^ " vs " ^ Int.toString kb)
        else ()
      val batchA = List.take (sa, r1 - 2)
      val batchB = List.take (sb, r2 - 2)
      val batchOut = I.broadcastShapes (batchA, batchB)
      val outShp = batchOut @ [m, n]
      val outSize = I.validateShape outShp
      val batchSize = List.foldl op * 1 batchOut
      val res =
        if outSize = 0 then I.zeros dt outShp
        else if batchSize = 1 then
          let
            val a2 = I.reshape (a1, [m, ka])
            val b2 = I.reshape (b1, [kb, n])
            val c2 = gemm {transA = NoTrans, transB = NoTrans, alpha = #one rops, a = a2, b = b2, beta = #zero rops, c = NONE}
          in
            I.reshape (c2, outShp)
          end
        else
          let
            val ba = I.broadcastTo (a1, batchOut @ [m, ka])
            val bb = I.broadcastTo (b1, batchOut @ [kb, n])
            val ba3 = I.reshape (ba, [batchSize, m, ka])
            val bb3 = I.reshape (bb, [batchSize, kb, n])
            val outM = I.mutZeros dt [batchSize, m, n]
            val oneVal = #one rops
            val zeroVal = #zero rops
            fun loop bIdx =
              if bIdx >= batchSize then ()
              else
                let
                  val aSlice = I.slice (ba3, [I.Idx bIdx])
                  val bSlice = I.slice (bb3, [I.Idx bIdx])
                  val cSlice = I.mutSliceView (outM, [I.Idx bIdx])
                in
                  gemmInto {transA = NoTrans, transB = NoTrans, alpha = oneVal, a = aSlice, b = bSlice, beta = zeroVal, c = cSlice};
                  loop (bIdx + 1)
                end
            val () = loop 0
          in
            I.reshape (I.mutFreeze outM, outShp)
          end
      val res1 = if prepA then I.squeeze (res, SOME [List.length outShp - 2]) else res
      val res2 = if appB then I.squeeze (res1, SOME [I.rank res1 - 1]) else res1
    in
      res2
    end

  fun bmm (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("bmm", a, b)
    in
      case (I.shape a, I.shape b) of
        ([ba, m, ka], [bb, kb, n]) =>
          if ba <> bb then
            TensorError.fail (TensorError.ShapeMismatch,
              "bmm batch size mismatch: " ^ Int.toString ba ^ " vs " ^ Int.toString bb)
          else if ka <> kb then
            TensorError.fail (TensorError.ShapeMismatch,
              "bmm inner dimension mismatch: " ^ Int.toString ka ^ " vs " ^ Int.toString kb)
          else
            let
              val dt = I.dtype a
              val rops = getRingOps ("bmm", dt)
              val _ = I.validateShape [ba, m, n]
            in
              if ba = 0 orelse m = 0 orelse n = 0 then I.zeros dt [ba, m, n]
              else
                let
                  val outM = I.mutZeros dt [ba, m, n]
                  fun loop i =
                    if i >= ba then ()
                    else
                      (gemmInto {transA = NoTrans, transB = NoTrans, alpha = #one rops,
                                 a = I.slice (a, [I.Idx i]), b = I.slice (b, [I.Idx i]),
                                 beta = #zero rops, c = I.mutSliceView (outM, [I.Idx i])};
                       loop (i + 1))
                  val () = loop 0
                in
                  I.mutFreeze outM
                end
            end
      | _ => TensorError.fail (TensorError.ShapeMismatch, "bmm requires two 3-D tensors")
    end

  fun mv (a : 'a Tensor.t, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("mv", a, x)
      val ra = I.rank a
      val rx = I.rank x
      val () =
        if ra < 2 orelse rx < 1 then
          TensorError.fail (TensorError.ShapeMismatch, "mv requires rank(a) >= 2 and rank(x) >= 1")
        else ()
      val res = matmul (a, I.unsqueeze (x, rx))
    in
      I.squeeze (res, SOME [I.rank res - 1])
    end

  fun dot (x : 'a Tensor.t, y : 'a Tensor.t) : 'a =
    let
      val () = checkSameDtype ("dot", x, y)
      val nx = checkRank1 ("dot", "x", x)
      val ny = checkRank1 ("dot", "y", y)
      val () =
        if nx <> ny then
          TensorError.fail (TensorError.ShapeMismatch,
            "dot length mismatch: " ^ Int.toString nx ^ " vs " ^ Int.toString ny)
        else ()
      val dt = I.dtype x
      val rops = getRingOps ("dot", dt)
      val sx = I.store x
      val sy = I.store y
      val ox = I.offset x
      val oy = I.offset y
      val stx = case I.strides x of [s] => s | _ => 1
      val sty = case I.strides y of [s] => s | _ => 1
    in
      if nx = 0 then #zero rops
      else
        case (D.id dt, sx, sy) of
          (D.F64, D.SReal64 vx, D.SReal64 vy) =>
            let
              fun dLoop (i, acc) =
                if i >= nx then acc
                else dLoop (i + 1, acc + RealVector.sub (vx, ox + i * stx) * RealVector.sub (vy, oy + i * sty))
              val res = dLoop (0, 0.0)
            in
              case D.fromRealOpt dt of SOME f => f res | NONE => #zero rops
            end
        | (D.F16, D.SBytes vx, D.SBytes vy) =>
            let
              fun fLoop (i, acc) =
                if i >= nx then acc
                else
                  let
                    val xw = Word16.fromInt (Binary.getU16LE (vx, 2 * (ox + i * stx)))
                    val yw = Word16.fromInt (Binary.getU16LE (vy, 2 * (oy + i * sty)))
                    val xr = TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits xw)
                    val yr = TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits yw)
                  in
                    fLoop (i + 1, acc + xr * yr)
                  end
              val res = fLoop (0, 0.0)
            in
              case D.fromRealOpt dt of SOME f => f res | NONE => #zero rops
            end
        | (D.BF16, D.SBytes vx, D.SBytes vy) =>
            let
              fun bfLoop (i, acc) =
                if i >= nx then acc
                else
                  let
                    val xw = Word16.fromInt (Binary.getU16LE (vx, 2 * (ox + i * stx)))
                    val yw = Word16.fromInt (Binary.getU16LE (vy, 2 * (oy + i * sty)))
                    val xr = TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits xw)
                    val yr = TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits yw)
                  in
                    bfLoop (i + 1, acc + xr * yr)
                  end
              val res = bfLoop (0, 0.0)
            in
              case D.fromRealOpt dt of SOME f => f res | NONE => #zero rops
            end
        | _ =>
            let
              val addOp = #add rops
              val mulOp = #mul rops
              fun gLoop (i, acc) =
                if i >= nx then acc
                else gLoop (i + 1, addOp (acc, mulOp (D.subVec dt (sx, ox + i * stx), D.subVec dt (sy, oy + i * sty))))
            in
              gLoop (0, #zero rops)
            end
    end

  fun vdot (x : 'a Tensor.t, y : 'a Tensor.t) : 'a =
    let
      val () = checkSameDtype ("vdot", x, y)
      val nx = I.size x
      val ny = I.size y
      val () =
        if nx <> ny then
          TensorError.fail (TensorError.ShapeMismatch,
            "vdot size mismatch: " ^ Int.toString nx ^ " vs " ^ Int.toString ny)
        else ()
      val dt = I.dtype x
      val rops = getRingOps ("vdot", dt)
      val xFlat = I.ravel x
      val yFlat = I.ravel y
      val xConj = if D.isComplex (D.id dt) then Tensor.conj xFlat else xFlat
    in
      dot (xConj, yFlat)
    end

  (* ---- BLAS Level 1 ---- *)

  fun axpyInto {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.Mut.t} : unit =
    let
      val () = checkSameDtypeMut ("axpyInto", x, y)
      val () =
        if I.shape x <> I.mutShape y then
          TensorError.fail (TensorError.ShapeMismatch, "axpyInto: shape mismatch")
        else ()
      val dt = I.dtype x
      val rops = getRingOps ("axpyInto", dt)
      val addOp = #add rops
      val mulOp = #mul rops
      val sx = I.store x
      val my = I.mutStore y
    in
      if I.size x = 0 orelse isScalarZero (dt, rops, alpha) then ()
      else
        I.forEach2 (I.shape x, I.strides x, I.offset x, I.mutStrides y, I.mutOffset y, fn (ix, iy) =>
          D.updateArr dt (my, iy, addOp (mulOp (alpha, D.subVec dt (sx, ix)), D.subArr dt (my, iy))))
    end

  fun axpy {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} : 'a Tensor.t =
    let
      val () = checkSameDtype ("axpy", x, y)
      val m = I.mutThaw y
      val () = axpyInto {alpha = alpha, x = x, y = m}
    in
      I.mutFreeze m
    end

  fun scal (alpha : 'a, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype x
      val rops = getRingOps ("scal", dt)
      val mulOp = #mul rops
    in
      Tensor.map dt (fn v => mulOp (alpha, v)) x
    end

  fun nrm2 (x : 'a Tensor.t) : real =
    let
      val dt = I.dtype x
      val id = D.id dt
      val n = I.size x
    in
      if not (D.isFloat id) andalso not (D.isComplex id) then
        TensorError.fail (TensorError.UnsupportedDtype, "nrm2: requires float or complex dtype")
      else if n = 0 then 0.0
      else
        let
          val scale = ref 0.0
          val ssq = ref 1.0
          val sawInf = ref false
          val sawNan = ref false
          fun accum (v : real) : unit =
            if Real.isNan v then sawNan := true
            else if not (Real.isFinite v) then sawInf := true
            else
              let val av = Real.abs v
              in
                if av > 0.0 then
                  let val sc = !scale
                  in
                    if av > sc then
                      let val r = sc / av
                      in
                        ssq := 1.0 + !ssq * (r * r);
                        scale := av
                      end
                    else
                      let val r = av / sc
                      in
                        ssq := !ssq + r * r
                      end
                  end
                else ()
              end
          val st = I.store x
          val shp = I.shape x
          val str = I.strides x
          val off = I.offset x
          val () =
            case (id, st) of
              (D.F64, D.SReal64 v) =>
                forEachIdx (shp, str, off, fn idx => accum (RealVector.sub (v, idx)))
            | (D.C128, D.SReal64 v) =>
                forEachIdx (shp, str, off, fn idx =>
                  (accum (RealVector.sub (v, 2 * idx));
                   accum (RealVector.sub (v, 2 * idx + 1))))
            | _ =>
                if D.isFloat id then
                  let val toR = case D.toRealOpt dt of SOME f => f | NONE => fn _ => 0.0
                  in forEachIdx (shp, str, off, fn idx => accum (toR (D.subVec dt (st, idx)))) end
                else
                  let val toC = case D.toC128Opt dt of SOME f => f | NONE => fn _ => {re = 0.0, im = 0.0}
                  in
                    forEachIdx (shp, str, off, fn idx =>
                      let val {re, im} = toC (D.subVec dt (st, idx))
                      in accum re; accum im end)
                  end
        in
          if !sawNan then 0.0 / 0.0
          else if !sawInf then Real.posInf
          else !scale * Math.sqrt (!ssq)
        end
    end

  fun asum (x : 'a Tensor.t) : real =
    let
      val dt = I.dtype x
      val id = D.id dt
      val n = I.size x
    in
      if not (D.isFloat id) andalso not (D.isComplex id) then
        TensorError.fail (TensorError.UnsupportedDtype, "asum: requires float or complex dtype")
      else if n = 0 then 0.0
      else
        let
          val acc = ref 0.0
          val st = I.store x
          val shp = I.shape x
          val str = I.strides x
          val off = I.offset x
          val () =
            case (id, st) of
              (D.F64, D.SReal64 v) =>
                forEachIdx (shp, str, off, fn idx => acc := !acc + Real.abs (RealVector.sub (v, idx)))
            | (D.C128, D.SReal64 v) =>
                forEachIdx (shp, str, off, fn idx =>
                  acc := !acc + Real.abs (RealVector.sub (v, 2 * idx))
                              + Real.abs (RealVector.sub (v, 2 * idx + 1)))
            | _ =>
                if D.isFloat id then
                  let val toR = case D.toRealOpt dt of SOME f => f | NONE => fn _ => 0.0
                  in forEachIdx (shp, str, off, fn idx => acc := !acc + Real.abs (toR (D.subVec dt (st, idx)))) end
                else
                  let val toC = case D.toC128Opt dt of SOME f => f | NONE => fn _ => {re = 0.0, im = 0.0}
                  in
                    forEachIdx (shp, str, off, fn idx =>
                      let val {re, im} = toC (D.subVec dt (st, idx))
                      in acc := !acc + Real.abs re + Real.abs im end)
                  end
        in
          !acc
        end
    end

  fun iamax (x : 'a Tensor.t) : int =
    let
      val dt = I.dtype x
      val id = D.id dt
      val n = I.size x
      val () = if n = 0 then TensorError.fail (TensorError.InvalidShape, "iamax: empty tensor") else ()
      val () =
        if not (D.isFloat id) andalso not (D.isComplex id) then
          TensorError.fail (TensorError.UnsupportedDtype, "iamax: requires float or complex dtype")
        else ()
      val bestI = ref 0
      val bestV = ref ~1.0
      val foundNan = ref false
      val cur = ref 0
      fun step (m : real) : unit =
        let val i = !cur
        in
          cur := i + 1;
          if !foundNan then ()
          else if Real.isNan m then (bestI := i; bestV := m; foundNan := true)
          else if i = 0 orelse m > !bestV then (bestI := i; bestV := m)
          else ()
        end
      val st = I.store x
      val shp = I.shape x
      val str = I.strides x
      val off = I.offset x
      val () =
        case (id, st) of
          (D.F64, D.SReal64 v) =>
            forEachIdx (shp, str, off, fn idx => step (Real.abs (RealVector.sub (v, idx))))
        | (D.C128, D.SReal64 v) =>
            forEachIdx (shp, str, off, fn idx =>
              step (Real.abs (RealVector.sub (v, 2 * idx)) + Real.abs (RealVector.sub (v, 2 * idx + 1))))
        | _ =>
            if D.isFloat id then
              let val toR = case D.toRealOpt dt of SOME f => f | NONE => fn _ => 0.0
              in forEachIdx (shp, str, off, fn idx => step (Real.abs (toR (D.subVec dt (st, idx))))) end
            else
              let val toC = case D.toC128Opt dt of SOME f => f | NONE => fn _ => {re = 0.0, im = 0.0}
              in
                forEachIdx (shp, str, off, fn idx =>
                  let val {re, im} = toC (D.subVec dt (st, idx))
                  in step (Real.abs re + Real.abs im) end)
              end
    in
      !bestI
    end

  fun rotg (a : real, b : real) : {c : real, s : real, r : real, z : real} =
    if Real.isNan a orelse Real.isNan b then
      let val nan = 0.0 / 0.0 in {c = nan, s = nan, r = nan, z = nan} end
    else
      let
        val aa = Real.abs a
        val bb = Real.abs b
        val roe = if aa > bb then a else b
        val scale = Real.max (aa, bb)
      in
        if Real.== (scale, 0.0) then {c = 1.0, s = 0.0, r = 0.0, z = 0.0}
        else if not (Real.isFinite scale) then
          if Real.isFinite bb then
            let val c = Real.copySign (1.0, a)
            in {c = c, s = 0.0, r = Real.copySign (Real.posInf, a), z = 0.0} end
          else if Real.isFinite aa then
            let val s = Real.copySign (1.0, b)
            in {c = 0.0, s = s, r = Real.copySign (Real.posInf, b), z = 1.0} end
          else
            let val nan = 0.0 / 0.0 in {c = nan, s = nan, r = nan, z = nan} end
        else
          let
            val sa = a / scale
            val sb = b / scale
            val h = Real.copySign (Math.sqrt (sa * sa + sb * sb), roe)
            val r = scale * h
            val c = sa / h
            val s = sb / h
            val z = if aa > bb then s else if not (Real.== (c, 0.0)) then 1.0 / c else 1.0
          in
            {c = c, s = s, r = r, z = z}
          end
      end

  fun rot {c : real, s : real, x : Tensor.f64, y : Tensor.f64} : Tensor.f64 * Tensor.f64 =
    let
      val nx = checkRank1 ("rot", "x", x)
      val ny = checkRank1 ("rot", "y", y)
      val () =
        if nx <> ny then
          TensorError.fail (TensorError.ShapeMismatch, "rot: vector lengths differ")
        else ()
      val xv = I.toRealVector x
      val yv = I.toRealVector y
      val xOut = RealVector.tabulate (nx, fn i => c * RealVector.sub (xv, i) + s * RealVector.sub (yv, i))
      val yOut = RealVector.tabulate (nx, fn i => c * RealVector.sub (yv, i) - s * RealVector.sub (xv, i))
    in
      (I.fromRealVector ([nx], xOut), I.fromRealVector ([nx], yOut))
    end

  (* ---- BLAS Level 2 ---- *)

  fun gemv {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t,
            beta : 'a, y : 'a Tensor.t option} : 'a Tensor.t =
    let
      val () = checkSameDtype ("gemv", a, x)
      val (ra, ca) = checkRank2 ("gemv", "a", a)
      val nx = checkRank1 ("gemv", "x", x)
      val (mOut, kIn) = case trans of NoTrans => (ra, ca) | _ => (ca, ra)
      val () =
        if nx <> kIn then
          TensorError.fail (TensorError.ShapeMismatch,
            "gemv: x length " ^ Int.toString nx ^ " <> expected " ^ Int.toString kIn)
        else ()
      val x2 = I.unsqueeze (x, 1)
      val y2Opt =
        case y of
          NONE => NONE
        | SOME yv =>
            let
              val () = checkSameDtype ("gemv", a, yv)
              val ny = checkRank1 ("gemv", "y", yv)
              val () =
                if ny <> mOut then
                  TensorError.fail (TensorError.ShapeMismatch,
                    "gemv: y length " ^ Int.toString ny ^ " <> expected " ^ Int.toString mOut)
                else ()
            in SOME (I.unsqueeze (yv, 1)) end
      val res2 = gemm {transA = trans, transB = NoTrans, alpha = alpha, a = a, b = x2, beta = beta, c = y2Opt}
    in
      I.squeeze (res2, SOME [1])
    end

  fun materializeSymOrHerm (isHerm : bool, up : uplo, a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val id = D.id dt
      val (m, n) = checkRank2 (if isHerm then "hemv/hemm" else "symv/symm", "a", a)
      val () =
        if m <> n then
          TensorError.fail (TensorError.ShapeMismatch, "symmetric/Hermitian matrix must be square")
        else ()
    in
      if m = 0 then I.zeros dt [0, 0]
      else if isHerm andalso D.isComplex id then
        let
          val toC = case D.toC128Opt dt of SOME f => f | NONE => fn _ => {re = 0.0, im = 0.0}
          val fromC = case D.fromC128Opt dt of SOME f => f | NONE => fn _ => D.zeroOf dt
        in
          I.tabulate dt ([n, n], fn [i, j] =>
            if i = j then
              let val {re, ...} = toC (I.get (a, [i, i])) in fromC {re = re, im = 0.0} end
            else
              let
                val useDirect = case up of Upper => i < j | Lower => i > j
              in
                if useDirect then I.get (a, [i, j])
                else fromC (c128Conj (toC (I.get (a, [j, i]))))
              end
          | _ => D.zeroOf dt)
        end
      else
        I.tabulate dt ([n, n], fn [i, j] =>
          let
            val useDirect = case up of Upper => i <= j | Lower => i >= j
          in
            if useDirect then I.get (a, [i, j]) else I.get (a, [j, i])
          end
        | _ => D.zeroOf dt)
    end

  fun symv {uplo = up, alpha, a, x, beta, y} =
    gemv {trans = NoTrans, alpha = alpha, a = materializeSymOrHerm (false, up, a), x = x, beta = beta, y = y}

  fun hemv {uplo = up, alpha, a, x, beta, y} =
    gemv {trans = NoTrans, alpha = alpha, a = materializeSymOrHerm (true, up, a), x = x, beta = beta, y = y}

  fun materializeTriangular (up : uplo, tr : trans, dg : diag, a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val rops = getRingOps ("trmv/trmm", dt)
      val id = D.id dt
      val (m, n) = checkRank2 ("trmv/trmm", "a", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "triangular matrix must be square") else ()
      val oneVal = #one rops
      val zeroVal = #zero rops
      val isUnit = case dg of UnitDiag => true | NonUnit => false
      val isConj = case tr of ConjTrans => true | _ => false
      val isTr = case tr of NoTrans => false | _ => true
    in
      I.tabulate dt ([n, n], fn [i, j] =>
        let
          val (rSrc, cSrc) = if isTr then (j, i) else (i, j)
          val inTri =
            case (up, isTr) of
              (Upper, false) => i <= j
            | (Lower, false) => i >= j
            | (Upper, true) => i >= j
            | (Lower, true) => i <= j
        in
          if not inTri then zeroVal
          else if i = j andalso isUnit then oneVal
          else
            let val v = I.get (a, [rSrc, cSrc])
            in
              if isConj andalso D.isComplex id then
                case (D.toC128Opt dt, D.fromC128Opt dt) of
                  (SOME toC, SOME fromC) => fromC (c128Conj (toC v))
                | _ => v
              else v
            end
        end
      | _ => zeroVal)
    end

  fun trmv {uplo = up, trans = tr, diag = dg} (a : 'a Tensor.t, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("trmv", a, x)
      val dt = I.dtype a
      val rops = getRingOps ("trmv", dt)
      val aFull = materializeTriangular (up, tr, dg, a)
    in
      gemv {trans = NoTrans, alpha = #one rops, a = aFull, x = x, beta = #zero rops, y = NONE}
    end

  fun gerImpl (conjY : bool) {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} : 'a Tensor.t =
    let
      val () = checkSameDtype ("ger", x, y)
      val m = checkRank1 ("ger", "x", x)
      val n = checkRank1 ("ger", "y", y)
      val dt = I.dtype x
      val rops = getRingOps ("ger", dt)
      val x2 = I.unsqueeze (x, 1)
      val y2 = I.unsqueeze (y, 0)
      val trB = if conjY then ConjTrans else Trans
      val y2c = I.unsqueeze (y, 1)
      val cOpt =
        case a of
          NONE => NONE
        | SOME a0 =>
            let
              val () = checkSameDtype ("ger", x, a0)
              val (ra, ca) = checkRank2 ("ger", "a", a0)
              val () = if ra <> m orelse ca <> n then TensorError.fail (TensorError.ShapeMismatch, "ger: a shape mismatch") else ()
            in SOME a0 end
      val _ = y2
    in
      gemm {transA = NoTrans, transB = trB, alpha = alpha, a = x2, b = y2c, beta = #one rops, c = cOpt}
    end

  fun ger args = gerImpl false args
  fun gerc args = gerImpl true args

  fun updateTriangle (isHerm : bool, up : uplo, dst : 'a Tensor.Mut.t, src : 'a Tensor.t) : unit =
    let
      val n = case I.mutShape dst of [r, _] => r | _ => 0
      val dt = I.mutDtype dst
      val id = D.id dt
      val toC = D.toC128Opt dt
      val fromC = D.fromC128Opt dt
      fun loopI i =
        if i >= n then ()
        else
          let
            fun loopJ j =
              if j >= n then ()
              else
                let
                  val inTri = case up of Upper => i <= j | Lower => i >= j
                in
                  if inTri then
                    let
                      val v0 = I.get (src, [i, j])
                      val v =
                        if isHerm andalso i = j andalso D.isComplex id then
                          case (toC, fromC) of
                            (SOME f, SOME g) => g {re = #re (f v0), im = 0.0}
                          | _ => v0
                        else v0
                    in
                      I.mutSet (dst, [i, j], v)
                    end
                  else ();
                  loopJ (j + 1)
                end
          in loopJ 0; loopI (i + 1) end
    in
      loopI 0
    end

  fun syr {uplo = up, alpha : 'a, x : 'a Tensor.t, a : 'a Tensor.t} : 'a Tensor.t =
    let
      val () = checkSameDtype ("syr", x, a)
      val n = checkRank1 ("syr", "x", x)
      val (ra, ca) = checkRank2 ("syr", "a", a)
      val () = if ra <> n orelse ca <> n then TensorError.fail (TensorError.ShapeMismatch, "syr: shape mismatch") else ()
      val fullUpd = ger {alpha = alpha, x = x, y = x, a = SOME a}
      val m = I.mutThaw a
      val () = updateTriangle (false, up, m, fullUpd)
    in
      I.mutFreeze m
    end

  fun her {uplo = up, alpha : real, x : 'a Tensor.t, a : 'a Tensor.t} : 'a Tensor.t =
    let
      val () = checkSameDtype ("her", x, a)
      val dt = I.dtype a
      val n = checkRank1 ("her", "x", x)
      val (ra, ca) = checkRank2 ("her", "a", a)
      val () = if ra <> n orelse ca <> n then TensorError.fail (TensorError.ShapeMismatch, "her: shape mismatch") else ()
      val alphaTyped =
        case D.fromRealOpt dt of
          SOME f => f alpha
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "her: unsupported dtype " ^ D.name dt)
      val fullUpd = gerc {alpha = alphaTyped, x = x, y = x, a = SOME a}
      val m = I.mutThaw a
      val () = updateTriangle (true, up, m, fullUpd)
    in
      I.mutFreeze m
    end

  fun syr2 {uplo = up, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} : 'a Tensor.t =
    let
      val () = checkSameDtype ("syr2", x, y)
      val () = checkSameDtype ("syr2", x, a)
      val n = checkRank1 ("syr2", "x", x)
      val ny = checkRank1 ("syr2", "y", y)
      val (ra, ca) = checkRank2 ("syr2", "a", a)
      val () =
        if n <> ny orelse ra <> n orelse ca <> n then
          TensorError.fail (TensorError.ShapeMismatch, "syr2: shape mismatch")
        else ()
      val t1 = ger {alpha = alpha, x = x, y = y, a = SOME a}
      val t2 = ger {alpha = alpha, x = y, y = x, a = SOME t1}
      val m = I.mutThaw a
      val () = updateTriangle (false, up, m, t2)
    in
      I.mutFreeze m
    end

  fun her2 {uplo = up, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} : 'a Tensor.t =
    let
      val () = checkSameDtype ("her2", x, y)
      val () = checkSameDtype ("her2", x, a)
      val dt = I.dtype a
      val id = D.id dt
      val n = checkRank1 ("her2", "x", x)
      val ny = checkRank1 ("her2", "y", y)
      val (ra, ca) = checkRank2 ("her2", "a", a)
      val () =
        if n <> ny orelse ra <> n orelse ca <> n then
          TensorError.fail (TensorError.ShapeMismatch, "her2: shape mismatch")
        else ()
      val conjAlpha =
        if D.isComplex id then
          case (D.toC128Opt dt, D.fromC128Opt dt) of
            (SOME f, SOME g) => g (c128Conj (f alpha))
          | _ => alpha
        else alpha
      val t1 = gerc {alpha = alpha, x = x, y = y, a = SOME a}
      val t2 = gerc {alpha = conjAlpha, x = y, y = x, a = SOME t1}
      val m = I.mutThaw a
      val () = updateTriangle (true, up, m, t2)
    in
      I.mutFreeze m
    end

  (* ---- BLAS Level 3: SYMM, HEMM, SYRK, HERK, SYR2K, HER2K, TRMM, TRSM ---- *)

  fun symm {side = sd, uplo = up, alpha, a, b, beta, c} =
    let
      val () = checkSameDtype ("symm", a, b)
      val aFull = materializeSymOrHerm (false, up, a)
    in
      case sd of
        Left => gemm {transA = NoTrans, transB = NoTrans, alpha = alpha, a = aFull, b = b, beta = beta, c = c}
      | Right => gemm {transA = NoTrans, transB = NoTrans, alpha = alpha, a = b, b = aFull, beta = beta, c = c}
    end

  fun hemm {side = sd, uplo = up, alpha, a, b, beta, c} =
    let
      val () = checkSameDtype ("hemm", a, b)
      val aFull = materializeSymOrHerm (true, up, a)
    in
      case sd of
        Left => gemm {transA = NoTrans, transB = NoTrans, alpha = alpha, a = aFull, b = b, beta = beta, c = c}
      | Right => gemm {transA = NoTrans, transB = NoTrans, alpha = alpha, a = b, b = aFull, beta = beta, c = c}
    end

  fun syrk {uplo = up, trans = tr, alpha, a, beta, c} =
    let
      val dt = I.dtype a
      val (ra, ca) = checkRank2 ("syrk", "a", a)
      val (n, k, trA, trB) =
        case tr of
          NoTrans => (ra, ca, NoTrans, Trans)
        | _ => (ca, ra, Trans, NoTrans)
      val _ = k
      val cBase =
        case c of
          NONE => I.zeros dt [n, n]
        | SOME c0 =>
            let
              val () = checkSameDtype ("syrk", a, c0)
              val (rc, cc) = checkRank2 ("syrk", "c", c0)
              val () = if rc <> n orelse cc <> n then TensorError.fail (TensorError.ShapeMismatch, "syrk: c shape mismatch") else ()
            in c0 end
      val fullUpd = gemm {transA = trA, transB = trB, alpha = alpha, a = a, b = a, beta = beta, c = SOME cBase}
      val m = I.mutThaw cBase
      val () = updateTriangle (false, up, m, fullUpd)
    in
      I.mutFreeze m
    end

  fun herk {uplo = up, trans = tr, alpha : real, a, beta : real, c} =
    let
      val dt = I.dtype a
      val (ra, ca) = checkRank2 ("herk", "a", a)
      val n = case tr of NoTrans => ra | _ => ca
      val (trA, trB) = case tr of NoTrans => (NoTrans, ConjTrans) | _ => (ConjTrans, NoTrans)
      val toScalar =
        case D.fromRealOpt dt of
          SOME f => f
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "herk: unsupported dtype " ^ D.name dt)
      val cBase =
        case c of
          NONE => I.zeros dt [n, n]
        | SOME c0 =>
            let
              val () = checkSameDtype ("herk", a, c0)
              val (rc, cc) = checkRank2 ("herk", "c", c0)
              val () = if rc <> n orelse cc <> n then TensorError.fail (TensorError.ShapeMismatch, "herk: c shape mismatch") else ()
            in c0 end
      val fullUpd = gemm {transA = trA, transB = trB, alpha = toScalar alpha, a = a, b = a, beta = toScalar beta, c = SOME cBase}
      val m = I.mutThaw cBase
      val () = updateTriangle (true, up, m, fullUpd)
    in
      I.mutFreeze m
    end

  fun syr2k {uplo = up, trans = tr, alpha, a, b, beta, c} =
    let
      val () = checkSameDtype ("syr2k", a, b)
      val dt = I.dtype a
      val rops = getRingOps ("syr2k", dt)
      val (ra, ca) = checkRank2 ("syr2k", "a", a)
      val (rb, cb) = checkRank2 ("syr2k", "b", b)
      val () = if ra <> rb orelse ca <> cb then TensorError.fail (TensorError.ShapeMismatch, "syr2k: a and b shape mismatch") else ()
      val (n, trA, trB) = case tr of NoTrans => (ra, NoTrans, Trans) | _ => (ca, Trans, NoTrans)
      val cBase =
        case c of
          NONE => I.zeros dt [n, n]
        | SOME c0 =>
            let
              val () = checkSameDtype ("syr2k", a, c0)
              val (rc, cc) = checkRank2 ("syr2k", "c", c0)
              val () = if rc <> n orelse cc <> n then TensorError.fail (TensorError.ShapeMismatch, "syr2k: c shape mismatch") else ()
            in c0 end
      val u1 = gemm {transA = trA, transB = trB, alpha = alpha, a = a, b = b, beta = beta, c = SOME cBase}
      val u2 = gemm {transA = trA, transB = trB, alpha = alpha, a = b, b = a, beta = #one rops, c = SOME u1}
      val m = I.mutThaw cBase
      val () = updateTriangle (false, up, m, u2)
    in
      I.mutFreeze m
    end

  fun her2k {uplo = up, trans = tr, alpha : 'a, a, b, beta : real, c} =
    let
      val () = checkSameDtype ("her2k", a, b)
      val dt = I.dtype a
      val id = D.id dt
      val rops = getRingOps ("her2k", dt)
      val (ra, ca) = checkRank2 ("her2k", "a", a)
      val (rb, cb) = checkRank2 ("her2k", "b", b)
      val () = if ra <> rb orelse ca <> cb then TensorError.fail (TensorError.ShapeMismatch, "her2k: a and b shape mismatch") else ()
      val n = case tr of NoTrans => ra | _ => ca
      val (trA, trB) = case tr of NoTrans => (NoTrans, ConjTrans) | _ => (ConjTrans, NoTrans)
      val betaTyped =
        case D.fromRealOpt dt of
          SOME f => f beta
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "her2k: unsupported dtype " ^ D.name dt)
      val conjAlpha =
        if D.isComplex id then
          case (D.toC128Opt dt, D.fromC128Opt dt) of
            (SOME f, SOME g) => g (c128Conj (f alpha))
          | _ => alpha
        else alpha
      val cBase =
        case c of
          NONE => I.zeros dt [n, n]
        | SOME c0 =>
            let
              val () = checkSameDtype ("her2k", a, c0)
              val (rc, cc) = checkRank2 ("her2k", "c", c0)
              val () = if rc <> n orelse cc <> n then TensorError.fail (TensorError.ShapeMismatch, "her2k: c shape mismatch") else ()
            in c0 end
      val u1 = gemm {transA = trA, transB = trB, alpha = alpha, a = a, b = b, beta = betaTyped, c = SOME cBase}
      val u2 = gemm {transA = trA, transB = trB, alpha = conjAlpha, a = b, b = a, beta = #one rops, c = SOME u1}
      val m = I.mutThaw cBase
      val () = updateTriangle (true, up, m, u2)
    in
      I.mutFreeze m
    end

  fun trmm {side = sd, uplo = up, trans = tr, diag = dg, alpha : 'a} (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("trmm", a, b)
      val dt = I.dtype a
      val rops = getRingOps ("trmm", dt)
      val aFull = materializeTriangular (up, tr, dg, a)
    in
      case sd of
        Left => gemm {transA = NoTrans, transB = NoTrans, alpha = alpha, a = aFull, b = b, beta = #zero rops, c = NONE}
      | Right => gemm {transA = NoTrans, transB = NoTrans, alpha = alpha, a = b, b = aFull, beta = #zero rops, c = NONE}
    end

  (* Blocked recursive TRSM solving op(A) * X = alpha * B (Left) or X * op(A) = alpha * B (Right) *)
  fun trsmLeftBase (up : uplo, tr : trans, dg : diag, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val fops = getFieldOps ("trsm", dt)
      val rops = #ring fops
      val (m, n) = case I.shape b of [r, c] => (r, c) | _ => (0, 0)
    in
      if m = 0 orelse n = 0 then I.zeros dt [m, n]
      else
        let
          val id = D.id dt
          val isUnit = case dg of UnitDiag => true | NonUnit => false
          val isConj = case tr of ConjTrans => true | _ => false
          val isTr = case tr of NoTrans => false | _ => true
          val effLower = case (up, isTr) of (Lower, false) => true | (Upper, true) => true | _ => false
          val xM = I.mutZeros dt [m, n]
          val aVec = I.toVector a
          val bVec = I.toVector b
          fun getA (i, j) =
            let
              val raw = Vector.sub (aVec, if isTr then j * m + i else i * m + j)
            in
              if isConj andalso D.isComplex id then
                case (D.toC128Opt dt, D.fromC128Opt dt) of
                  (SOME f, SOME g) => g (c128Conj (f raw))
                | _ => raw
              else raw
            end
        in
          if id = D.F64 then
            let
              val alphaR = case D.toRealOpt dt of SOME f => f alpha | NONE => 1.0
              val aVec64 = case I.store a of D.SReal64 v => v | _ => RealVector.fromList []
              val (sa0, sa1) = case I.strides a of [x0, x1] => (x0, x1) | _ => (m, 1)
              val aOff0 = I.offset a
              val aArr = RealVector.tabulate (m * m, fn idx =>
                let val i = idx div m val j = idx mod m
                in RealVector.sub (aVec64, aOff0 + (if isTr then j * sa0 + i * sa1 else i * sa0 + j * sa1)) end)
              val xArr = getF64Arr xM
              val bArr = case I.store b of D.SReal64 v => v | _ => RealVector.fromList []
              val (sb0, sb1) = case I.strides b of [x0, x1] => (x0, x1) | _ => (n, 1)
              val bOff0 = I.offset b
              fun solveCol j =
                if j >= n then ()
                else if effLower then
                  let
                    fun fwd i =
                      if i >= m then ()
                      else
                        let
                          val s0 = alphaR * RealVector.sub (bArr, bOff0 + i * sb0 + j * sb1)
                          fun sumK (k, acc) =
                            if k >= i then acc
                            else sumK (k + 1, acc - RealVector.sub (aArr, i * m + k) * RealArray.sub (xArr, k * n + j))
                          val num = sumK (0, s0)
                          val xi = if isUnit then num else num / RealVector.sub (aArr, i * m + i)
                        in
                          RealArray.update (xArr, i * n + j, xi);
                          fwd (i + 1)
                        end
                  in fwd 0; solveCol (j + 1) end
                else
                  let
                    fun bwd i =
                      if i < 0 then ()
                      else
                        let
                          val s0 = alphaR * RealVector.sub (bArr, bOff0 + i * sb0 + j * sb1)
                          fun sumK (k, acc) =
                            if k >= m then acc
                            else sumK (k + 1, acc - RealVector.sub (aArr, i * m + k) * RealArray.sub (xArr, k * n + j))
                          val num = sumK (i + 1, s0)
                          val xi = if isUnit then num else num / RealVector.sub (aArr, i * m + i)
                        in
                          RealArray.update (xArr, i * n + j, xi);
                          bwd (i - 1)
                        end
                  in bwd (m - 1); solveCol (j + 1) end
              val () = solveCol 0
            in
              I.mutFreeze xM
            end
          else
            let
              val mulOp = #mul rops
              val subOp = #sub rops
              val divOp = #div fops
              val ms = I.mutStore xM
              fun solveCol j =
                if j >= n then ()
                else if effLower then
                  let
                    fun fwd i =
                      if i >= m then ()
                      else
                        let
                          val s0 = mulOp (alpha, Vector.sub (bVec, i * n + j))
                          fun sumK (k, acc) =
                            if k >= i then acc
                            else sumK (k + 1, subOp (acc, mulOp (getA (i, k), D.subArr dt (ms, k * n + j))))
                          val num = sumK (0, s0)
                          val xi = if isUnit then num else divOp (num, getA (i, i))
                        in
                          D.updateArr dt (ms, i * n + j, xi);
                          fwd (i + 1)
                        end
                  in fwd 0; solveCol (j + 1) end
                else
                  let
                    fun bwd i =
                      if i < 0 then ()
                      else
                        let
                          val s0 = mulOp (alpha, Vector.sub (bVec, i * n + j))
                          fun sumK (k, acc) =
                            if k >= m then acc
                            else sumK (k + 1, subOp (acc, mulOp (getA (i, k), D.subArr dt (ms, k * n + j))))
                          val num = sumK (i + 1, s0)
                          val xi = if isUnit then num else divOp (num, getA (i, i))
                        in
                          D.updateArr dt (ms, i * n + j, xi);
                          bwd (i - 1)
                        end
                  in bwd (m - 1); solveCol (j + 1) end
              val () = solveCol 0
            in
              I.mutFreeze xM
            end
        end
    end

  fun trsmLeftRec (up : uplo, tr : trans, dg : diag, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val rops = getRingOps ("trsm", dt)
      val m = I.dim (b, 0)
    in
      if m <= 32 then trsmLeftBase (up, tr, dg, alpha, a, b)
      else
        let
          val m1 = m div 2
          val isTr = case tr of NoTrans => false | _ => true
          val effLower = case (up, isTr) of (Lower, false) => true | (Upper, true) => true | _ => false
          val r0 = I.Range {start = SOME 0, stop = SOME m1, step = SOME 1}
          val r1 = I.Range {start = SOME m1, stop = NONE, step = SOME 1}
          val a00 = I.slice (a, [r0, r0])
          val a11 = I.slice (a, [r1, r1])
          val b0 = I.slice (b, [r0, I.All])
          val b1 = I.slice (b, [r1, I.All])
          val negOne = #neg rops (#one rops)
          val oneVal = #one rops
        in
          if effLower then
            let
              val x0 = trsmLeftRec (up, tr, dg, alpha, a00, b0)
              val aOffBlk = if isTr then I.slice (a, [r0, r1]) else I.slice (a, [r1, r0])
              val rhs1 = gemm {transA = tr, transB = NoTrans, alpha = negOne, a = aOffBlk, b = x0, beta = alpha, c = SOME b1}
              val x1 = trsmLeftRec (up, tr, dg, oneVal, a11, rhs1)
            in
              Tensor.concat {axis = 0} [x0, x1]
            end
          else
            let
              val x1 = trsmLeftRec (up, tr, dg, alpha, a11, b1)
              val aOffBlk = if isTr then I.slice (a, [r1, r0]) else I.slice (a, [r0, r1])
              val rhs0 = gemm {transA = tr, transB = NoTrans, alpha = negOne, a = aOffBlk, b = x1, beta = alpha, c = SOME b0}
              val x0 = trsmLeftRec (up, tr, dg, oneVal, a00, rhs0)
            in
              Tensor.concat {axis = 0} [x0, x1]
            end
        end
    end

  fun trsm {side = sd, uplo = up, trans = tr, diag = dg, alpha : 'a} (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("trsm", a, b)
      val dt = I.dtype a
      val fops = getFieldOps ("trsm", dt)
      val rops = #ring fops
      val (ra, ca) = checkRank2 ("trsm", "a", a)
      val (rb, cb) = checkRank2 ("trsm", "b", b)
      val () =
        if ra <> ca then TensorError.fail (TensorError.ShapeMismatch, "trsm: matrix a must be square")
        else
          case sd of
            Left => if ra <> rb then TensorError.fail (TensorError.ShapeMismatch, "trsm Left: a and b row mismatch") else ()
          | Right => if ra <> cb then TensorError.fail (TensorError.ShapeMismatch, "trsm Right: a and b col mismatch") else ()
    in
      if isScalarZero (dt, rops, alpha) orelse rb = 0 orelse cb = 0 then
        I.zeros dt [rb, cb]
      else
      case sd of
        Left => trsmLeftRec (up, tr, dg, alpha, a, b)
      | Right =>
          (case tr of
             NoTrans =>
               I.transpose2d (trsmLeftRec (up, Trans, dg, alpha, a, I.transpose2d b))
           | Trans =>
               I.transpose2d (trsmLeftRec (up, NoTrans, dg, alpha, a, I.transpose2d b))
           | ConjTrans =>
               let
                 val id = D.id dt
                 val conjAlpha =
                   if D.isComplex id then
                     case (D.toC128Opt dt, D.fromC128Opt dt) of
                       (SOME f, SOME g) => g (c128Conj (f alpha))
                     | _ => alpha
                   else alpha
                 val bh = Tensor.conj (I.transpose2d b)
                 val y = trsmLeftRec (up, NoTrans, dg, conjAlpha, a, bh)
               in
                 Tensor.conj (I.transpose2d y)
               end)
    end

  fun trsv {uplo = up, trans = tr, diag = dg} (a : 'a Tensor.t, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtype ("trsv", a, x)
      val _ = checkRank1 ("trsv", "x", x)
      val dt = I.dtype a
      val rops = getRingOps ("trsv", dt)
      val sol2 = trsm {side = Left, uplo = up, trans = tr, diag = dg, alpha = #one rops} (a, I.unsqueeze (x, 1))
    in
      I.squeeze (sol2, SOME [1])
    end

  (* ---- Modified Givens Rotations (`F06`) ---- *)

  datatype rotm_flag = RotmFull | RotmOffDiag | RotmDiag | RotmIdentity

  type rotm_params = {
    flag : rotm_flag,
    h11 : real,
    h12 : real,
    h21 : real,
    h22 : real
  }

  fun rotmg {d1 = d1In : real, d2 = d2In : real, x1 = x1In : real, y1 : real}
    : {d1 : real, d2 : real, x1 : real, params : rotm_params} =
    let
      val gam = 4096.0
      val gamsq = 16777216.0
      val rgamsq = 1.0 / gamsq
      fun zeroOut () =
        {d1 = 0.0, d2 = 0.0, x1 = 0.0,
         params = {flag = RotmFull, h11 = 0.0, h12 = 0.0, h21 = 0.0, h22 = 0.0}}
      fun promoteFull (fl, h11, h12, h21, h22) =
        case fl of
          RotmOffDiag => (RotmFull, 1.0, h12, h21, 1.0)
        | RotmDiag => (RotmFull, h11, 1.0, ~1.0, h22)
        | RotmIdentity => (RotmFull, 1.0, 0.0, 0.0, 1.0)
        | RotmFull => (RotmFull, h11, h12, h21, h22)
      fun rescaleD1 (d1, x1, fl, h11, h12, h21, h22) =
        if Real.== (d1, 0.0) orelse not (Real.isFinite d1) then (d1, x1, fl, h11, h12, h21, h22)
        else if d1 <= rgamsq then
          let val (fl', a11, a12, a21, a22) = promoteFull (fl, h11, h12, h21, h22)
          in rescaleD1 (d1 * gamsq, x1 / gam, fl', a11 / gam, a12 / gam, a21, a22) end
        else if d1 >= gamsq then
          let val (fl', a11, a12, a21, a22) = promoteFull (fl, h11, h12, h21, h22)
          in rescaleD1 (d1 / gamsq, x1 * gam, fl', a11 * gam, a12 * gam, a21, a22) end
        else (d1, x1, fl, h11, h12, h21, h22)
      fun rescaleD2 (d2, fl, h11, h12, h21, h22) =
        if Real.== (d2, 0.0) orelse not (Real.isFinite d2) then (d2, fl, h11, h12, h21, h22)
        else if Real.abs d2 <= rgamsq then
          let val (fl', a11, a12, a21, a22) = promoteFull (fl, h11, h12, h21, h22)
          in rescaleD2 (d2 * gamsq, fl', a11, a12, a21 / gam, a22 / gam) end
        else if Real.abs d2 >= gamsq then
          let val (fl', a11, a12, a21, a22) = promoteFull (fl, h11, h12, h21, h22)
          in rescaleD2 (d2 / gamsq, fl', a11, a12, a21 * gam, a22 * gam) end
        else (d2, fl, h11, h12, h21, h22)
    in
      if not (Real.isFinite d1In) orelse not (Real.isFinite d2In)
         orelse not (Real.isFinite x1In) orelse not (Real.isFinite y1) then
        TensorError.fail (TensorError.NonFiniteInput, "rotmg: non-finite input")
      else if d1In < 0.0 then zeroOut ()
      else
        let
          val p2 = d2In * y1
        in
          if Real.== (p2, 0.0) then
            {d1 = d1In, d2 = d2In, x1 = x1In,
             params = {flag = RotmIdentity, h11 = 0.0, h12 = 0.0, h21 = 0.0, h22 = 0.0}}
          else
            let
              val p1 = d1In * x1In
              val q2 = p2 * y1
              val q1 = p1 * x1In
              val initOpt =
                if Real.abs q1 > Real.abs q2 then
                  let
                    val h21 = ~y1 / x1In
                    val h12 = p2 / p1
                    val u = 1.0 - h12 * h21
                  in
                    if u > 0.0 then
                      SOME (d1In / u, d2In / u, x1In * u, RotmOffDiag, 1.0, h12, h21, 1.0)
                    else NONE
                  end
                else if q2 < 0.0 then NONE
                else
                  let
                    val h11 = p1 / p2
                    val h22 = x1In / y1
                    val u = 1.0 + h11 * h22
                  in
                    SOME (d2In / u, d1In / u, y1 * u, RotmDiag, h11, 1.0, ~1.0, h22)
                  end
            in
              case initOpt of
                NONE => zeroOut ()
              | SOME (d1a, d2a, x1a, fl0, a11, a12, a21, a22) =>
                  let
                    val (d1b, x1b, fl1, b11, b12, b21, b22) = rescaleD1 (d1a, x1a, fl0, a11, a12, a21, a22)
                    val (d2b, fl2, c11, c12, c21, c22) = rescaleD2 (d2a, fl1, b11, b12, b21, b22)
                  in
                    {d1 = d1b, d2 = d2b, x1 = x1b,
                     params = {flag = fl2, h11 = c11, h12 = c12, h21 = c21, h22 = c22}}
                  end
            end
        end
    end

  fun rotm {params = {flag, h11, h12, h21, h22} : rotm_params, x : Tensor.f64, y : Tensor.f64}
    : Tensor.f64 * Tensor.f64 =
    let
      val nx = checkRank1 ("rotm", "x", x)
      val ny = checkRank1 ("rotm", "y", y)
      val () =
        if nx <> ny then
          TensorError.fail (TensorError.ShapeMismatch, "rotm: vector length mismatch")
        else ()
    in
      case flag of
        RotmIdentity => (I.contiguous x, I.contiguous y)
      | _ =>
          let
            val xv = I.toRealVector x
            val yv = I.toRealVector y
            val (a11, a12, a21, a22) =
              case flag of
                RotmFull => (h11, h12, h21, h22)
              | RotmOffDiag => (1.0, h12, h21, 1.0)
              | RotmDiag => (h11, 1.0, ~1.0, h22)
              | RotmIdentity => (1.0, 0.0, 0.0, 1.0)
            val ox = RealVector.tabulate (nx, fn i =>
              a11 * RealVector.sub (xv, i) + a12 * RealVector.sub (yv, i))
            val oy = RealVector.tabulate (nx, fn i =>
              a21 * RealVector.sub (xv, i) + a22 * RealVector.sub (yv, i))
          in
            (I.fromRealVector ([nx], ox), I.fromRealVector ([nx], oy))
          end
    end

  (* ---- Banded & Packed Storage Types & BLAS Level 2 (`F06`) ---- *)

  type 'a banded = {
    m : int,
    n : int,
    kl : int,
    ku : int,
    data : 'a Tensor.t
  }

  type 'a sym_banded = {
    uplo : uplo,
    n : int,
    k : int,
    data : 'a Tensor.t
  }

  type 'a packed = {
    uplo : uplo,
    n : int,
    data : 'a Tensor.t
  }

  fun conjElem (dt : 'a TensorDtype.dtype, v : 'a) : 'a =
    if D.isComplex (D.id dt) then
      case (D.toC128Opt dt, D.fromC128Opt dt) of
        (SOME f, SOME g) => g (c128Conj (f v))
      | _ => v
    else v

  fun realPartElem (dt : 'a TensorDtype.dtype, v : 'a) : 'a =
    if D.isComplex (D.id dt) then
      case (D.toC128Opt dt, D.fromC128Opt dt) of
        (SOME f, SOME g) => g {re = #re (f v), im = 0.0}
      | _ => v
    else v

  fun packUpperIdx (i : int, j : int) : int = i + (j * (j + 1)) div 2
  fun packLowerIdx (n : int, i : int, j : int) : int = i + ((2 * n - j - 1) * j) div 2

  fun checkBanded (opName : string, {m, n, kl, ku, data} : 'a banded) : unit =
    if m < 0 orelse n < 0 orelse kl < 0 orelse ku < 0 then
      TensorError.fail (TensorError.InvalidShape, opName ^ ": negative dimension or bandwidth")
    else
      case I.shape data of
        [r, c] =>
          if r <> kl + ku + 1 orelse c <> n then
            TensorError.fail (TensorError.ShapeMismatch,
              opName ^ ": banded data must have shape [kl + ku + 1, n]")
          else ()
      | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": banded data must be 2-D")

  fun checkSymBanded (opName : string, {n, k, data, ...} : 'a sym_banded) : unit =
    if n < 0 orelse k < 0 then
      TensorError.fail (TensorError.InvalidShape, opName ^ ": negative dimension or bandwidth")
    else
      case I.shape data of
        [r, c] =>
          if r <> k + 1 orelse c <> n then
            TensorError.fail (TensorError.ShapeMismatch,
              opName ^ ": sym_banded data must have shape [k + 1, n]")
          else ()
      | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": sym_banded data must be 2-D")

  fun checkPacked (opName : string, {n, data, ...} : 'a packed) : unit =
    if n < 0 then
      TensorError.fail (TensorError.InvalidShape, opName ^ ": negative dimension")
    else
      case I.shape data of
        [len] =>
          if len <> (n * (n + 1)) div 2 then
            TensorError.fail (TensorError.ShapeMismatch,
              opName ^ ": packed data must have length n*(n+1)/2")
          else ()
      | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": packed data must be 1-D")

  fun initVecOut (opName : string, dt : 'a TensorDtype.dtype, rops : 'a TensorDtype.ring_ops,
                  outLen : int, beta : 'a, yOpt : 'a Tensor.t option) : 'a array =
    case yOpt of
      NONE => Array.array (outLen, #zero rops)
    | SOME y =>
        let
          val ny = checkRank1 (opName, "y", y)
          val () =
            if ny <> outLen then
              TensorError.fail (TensorError.ShapeMismatch, opName ^ ": y length mismatch")
            else ()
          val yv = I.toVector y
        in
          if isScalarZero (dt, rops, beta) then Array.array (outLen, #zero rops)
          else Array.tabulate (outLen, fn i => #mul rops (beta, Vector.sub (yv, i)))
        end

  fun gbmv {trans : trans, alpha : 'a, a = ab : 'a banded,
            x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} : 'a Tensor.t =
    let
      val {m, n, kl, ku, data} = ab
      val () = checkBanded ("gbmv", ab)
      val () = checkSameDtype ("gbmv", data, x)
      val () = case y of SOME y0 => checkSameDtype ("gbmv", data, y0) | NONE => ()
      val dt = I.dtype data
      val rops = getRingOps ("gbmv", dt)
      val nx = checkRank1 ("gbmv", "x", x)
      val (lenX, lenY) = case trans of NoTrans => (n, m) | _ => (m, n)
      val () = if nx <> lenX then TensorError.fail (TensorError.ShapeMismatch, "gbmv: x length mismatch") else ()
      val out = initVecOut ("gbmv", dt, rops, lenY, beta, y)
      val addOp = #add rops
      val mulOp = #mul rops
      val aVec = I.toVector data
      val xVec = I.toVector x
      fun getAB (r, c) = Vector.sub (aVec, r * n + c)
      val isConj = case trans of ConjTrans => true | _ => false
      val () =
        if m = 0 orelse n = 0 orelse isScalarZero (dt, rops, alpha) then ()
        else
          case trans of
            NoTrans =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val axj = mulOp (alpha, Vector.sub (xVec, j))
                      val iLo = Int.max (0, j - ku)
                      val iHi = Int.min (m - 1, j + kl)
                      fun loopI i =
                        if i > iHi then ()
                        else
                          let
                            val aij = getAB (ku + i - j, j)
                          in
                            Array.update (out, i, addOp (Array.sub (out, i), mulOp (aij, axj)));
                            loopI (i + 1)
                          end
                    in loopI iLo; loopJ (j + 1) end
              in loopJ 0 end
          | _ =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val iLo = Int.max (0, j - ku)
                      val iHi = Int.min (m - 1, j + kl)
                      fun loopI (i, acc) =
                        if i > iHi then acc
                        else
                          let
                            val aij0 = getAB (ku + i - j, j)
                            val aij = if isConj then conjElem (dt, aij0) else aij0
                          in
                            loopI (i + 1, addOp (acc, mulOp (aij, Vector.sub (xVec, i))))
                          end
                      val s = loopI (iLo, #zero rops)
                    in
                      Array.update (out, j, addOp (Array.sub (out, j), mulOp (alpha, s)));
                      loopJ (j + 1)
                    end
              in loopJ 0 end
    in
      I.fromList dt ([lenY], Array.foldr op :: [] out)
    end

  fun symOrHermBandedMv (opName : string, isHerm : bool, alpha : 'a,
                         ab : 'a sym_banded,
                         x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option) : 'a Tensor.t =
    let
      val {uplo, n, k, data} = ab
      val () = checkSymBanded (opName, ab)
      val () = checkSameDtype (opName, data, x)
      val () = case y of SOME y0 => checkSameDtype (opName, data, y0) | NONE => ()
      val dt = I.dtype data
      val rops = getRingOps (opName, dt)
      val nx = checkRank1 (opName, "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, opName ^ ": x length mismatch") else ()
      val out = initVecOut (opName, dt, rops, n, beta, y)
      val addOp = #add rops
      val mulOp = #mul rops
      val aVec = I.toVector data
      val xVec = I.toVector x
      fun getAB (r, c) = Vector.sub (aVec, r * n + c)
      val () =
        if n = 0 orelse isScalarZero (dt, rops, alpha) then ()
        else
          case uplo of
            Upper =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val xj = Vector.sub (xVec, j)
                      val temp1 = mulOp (alpha, xj)
                      val diag0 = getAB (k, j)
                      val diag = if isHerm then realPartElem (dt, diag0) else diag0
                      val iLo = Int.max (0, j - k)
                      fun loopI (i, acc2) =
                        if i >= j then acc2
                        else
                          let
                            val aij = getAB (k + i - j, j)
                            val aji = if isHerm then conjElem (dt, aij) else aij
                          in
                            Array.update (out, i, addOp (Array.sub (out, i), mulOp (temp1, aij)));
                            loopI (i + 1, addOp (acc2, mulOp (aji, Vector.sub (xVec, i))))
                          end
                      val acc2 = loopI (iLo, #zero rops)
                      val yj = addOp (Array.sub (out, j), addOp (mulOp (temp1, diag), mulOp (alpha, acc2)))
                    in
                      Array.update (out, j, yj);
                      loopJ (j + 1)
                    end
              in loopJ 0 end
          | Lower =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val xj = Vector.sub (xVec, j)
                      val temp1 = mulOp (alpha, xj)
                      val diag0 = getAB (0, j)
                      val diag = if isHerm then realPartElem (dt, diag0) else diag0
                      val () = Array.update (out, j, addOp (Array.sub (out, j), mulOp (temp1, diag)))
                      val iHi = Int.min (n - 1, j + k)
                      fun loopI (i, acc2) =
                        if i > iHi then acc2
                        else
                          let
                            val aij = getAB (i - j, j)
                            val aji = if isHerm then conjElem (dt, aij) else aij
                          in
                            Array.update (out, i, addOp (Array.sub (out, i), mulOp (temp1, aij)));
                            loopI (i + 1, addOp (acc2, mulOp (aji, Vector.sub (xVec, i))))
                          end
                      val acc2 = loopI (j + 1, #zero rops)
                    in
                      Array.update (out, j, addOp (Array.sub (out, j), mulOp (alpha, acc2)));
                      loopJ (j + 1)
                    end
              in loopJ 0 end
    in
      I.fromList dt ([n], Array.foldr op :: [] out)
    end

  fun sbmv {alpha, a, x, beta, y} = symOrHermBandedMv ("sbmv", false, alpha, a, x, beta, y)
  fun hbmv {alpha, a, x, beta, y} = symOrHermBandedMv ("hbmv", true, alpha, a, x, beta, y)

  fun tbmv {trans : trans, diag : diag} (ab : 'a sym_banded, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, k, data} = ab
      val () = checkSymBanded ("tbmv", ab)
      val () = checkSameDtype ("tbmv", data, x)
      val dt = I.dtype data
      val rops = getRingOps ("tbmv", dt)
      val nx = checkRank1 ("tbmv", "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "tbmv: x length mismatch") else ()
      val addOp = #add rops
      val mulOp = #mul rops
      val isUnit = case diag of UnitDiag => true | NonUnit => false
      val isConj = case trans of ConjTrans => true | _ => false
      val aVec = I.toVector data
      val xVec = I.toVector x
      fun getAB (r, c) =
        let val v = Vector.sub (aVec, r * n + c)
        in if isConj then conjElem (dt, v) else v end
      val out = Array.array (n, #zero rops)
      val () =
        if n = 0 then ()
        else
          case (uplo, trans) of
            (Upper, NoTrans) =>
              let
                fun loopI i =
                  if i >= n then ()
                  else
                    let
                      val jHi = Int.min (n - 1, i + k)
                      val dTerm = if isUnit then Vector.sub (xVec, i) else mulOp (getAB (k, i), Vector.sub (xVec, i))
                      fun loopJ (j, acc) =
                        if j > jHi then acc
                        else loopJ (j + 1, addOp (acc, mulOp (getAB (k + i - j, j), Vector.sub (xVec, j))))
                    in
                      Array.update (out, i, loopJ (i + 1, dTerm));
                      loopI (i + 1)
                    end
              in loopI 0 end
          | (Lower, NoTrans) =>
              let
                fun loopI i =
                  if i >= n then ()
                  else
                    let
                      val jLo = Int.max (0, i - k)
                      val dTerm = if isUnit then Vector.sub (xVec, i) else mulOp (getAB (0, i), Vector.sub (xVec, i))
                      fun loopJ (j, acc) =
                        if j >= i then acc
                        else loopJ (j + 1, addOp (acc, mulOp (getAB (i - j, j), Vector.sub (xVec, j))))
                    in
                      Array.update (out, i, loopJ (jLo, dTerm));
                      loopI (i + 1)
                    end
              in loopI 0 end
          | (Upper, _) =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val iLo = Int.max (0, j - k)
                      val dTerm = if isUnit then Vector.sub (xVec, j) else mulOp (getAB (k, j), Vector.sub (xVec, j))
                      fun loopI (i, acc) =
                        if i >= j then acc
                        else loopI (i + 1, addOp (acc, mulOp (getAB (k + i - j, j), Vector.sub (xVec, i))))
                    in
                      Array.update (out, j, loopI (iLo, dTerm));
                      loopJ (j + 1)
                    end
              in loopJ 0 end
          | (Lower, _) =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val iHi = Int.min (n - 1, j + k)
                      val dTerm = if isUnit then Vector.sub (xVec, j) else mulOp (getAB (0, j), Vector.sub (xVec, j))
                      fun loopI (i, acc) =
                        if i > iHi then acc
                        else loopI (i + 1, addOp (acc, mulOp (getAB (i - j, j), Vector.sub (xVec, i))))
                    in
                      Array.update (out, j, loopI (j + 1, dTerm));
                      loopJ (j + 1)
                    end
              in loopJ 0 end
    in
      I.fromList dt ([n], Array.foldr op :: [] out)
    end

  fun tbsv {trans : trans, diag : diag} (ab : 'a sym_banded, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, k, data} = ab
      val () = checkSymBanded ("tbsv", ab)
      val () = checkSameDtype ("tbsv", data, x)
      val dt = I.dtype data
      val fops = getFieldOps ("tbsv", dt)
      val rops = #ring fops
      val nx = checkRank1 ("tbsv", "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "tbsv: x length mismatch") else ()
      val subOp = #sub rops
      val mulOp = #mul rops
      val divOp = #div fops
      val isUnit = case diag of UnitDiag => true | NonUnit => false
      val isConj = case trans of ConjTrans => true | _ => false
      val aVec = I.toVector data
      val xVec = I.toVector x
      fun getAB (r, c) =
        let val v = Vector.sub (aVec, r * n + c)
        in if isConj then conjElem (dt, v) else v end
      fun checkNz d =
        if isScalarZero (dt, rops, d) then
          TensorError.fail (TensorError.SingularMatrix, "tbsv: zero diagonal entry")
        else d
      val out = Array.tabulate (n, fn i => Vector.sub (xVec, i))
      val () =
        if n = 0 then ()
        else
          case (uplo, trans) of
            (Upper, NoTrans) =>
              let
                fun loopJ j =
                  if j < 0 then ()
                  else
                    let
                      val xj = if isUnit then Array.sub (out, j) else divOp (Array.sub (out, j), checkNz (getAB (k, j)))
                      val () = Array.update (out, j, xj)
                      val iLo = Int.max (0, j - k)
                      fun loopI i =
                        if i >= j then ()
                        else (Array.update (out, i, subOp (Array.sub (out, i), mulOp (xj, getAB (k + i - j, j)))); loopI (i + 1))
                    in loopI iLo; loopJ (j - 1) end
              in loopJ (n - 1) end
          | (Lower, NoTrans) =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val xj = if isUnit then Array.sub (out, j) else divOp (Array.sub (out, j), checkNz (getAB (0, j)))
                      val () = Array.update (out, j, xj)
                      val iHi = Int.min (n - 1, j + k)
                      fun loopI i =
                        if i > iHi then ()
                        else (Array.update (out, i, subOp (Array.sub (out, i), mulOp (xj, getAB (i - j, j)))); loopI (i + 1))
                    in loopI (j + 1); loopJ (j + 1) end
              in loopJ 0 end
          | (Upper, _) =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val iLo = Int.max (0, j - k)
                      fun loopI (i, acc) =
                        if i >= j then acc
                        else loopI (i + 1, subOp (acc, mulOp (getAB (k + i - j, j), Array.sub (out, i))))
                      val rhs = loopI (iLo, Array.sub (out, j))
                      val xj = if isUnit then rhs else divOp (rhs, checkNz (getAB (k, j)))
                    in
                      Array.update (out, j, xj);
                      loopJ (j + 1)
                    end
              in loopJ 0 end
          | (Lower, _) =>
              let
                fun loopJ j =
                  if j < 0 then ()
                  else
                    let
                      val iHi = Int.min (n - 1, j + k)
                      fun loopI (i, acc) =
                        if i > iHi then acc
                        else loopI (i + 1, subOp (acc, mulOp (getAB (i - j, j), Array.sub (out, i))))
                      val rhs = loopI (j + 1, Array.sub (out, j))
                      val xj = if isUnit then rhs else divOp (rhs, checkNz (getAB (0, j)))
                    in
                      Array.update (out, j, xj);
                      loopJ (j - 1)
                    end
              in loopJ (n - 1) end
    in
      I.fromList dt ([n], Array.foldr op :: [] out)
    end

  fun symOrHermPackedMv (opName : string, isHerm : bool, alpha : 'a,
                         ap : 'a packed,
                         x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option) : 'a Tensor.t =
    let
      val {uplo, n, data} = ap
      val () = checkPacked (opName, ap)
      val () = checkSameDtype (opName, data, x)
      val () = case y of SOME y0 => checkSameDtype (opName, data, y0) | NONE => ()
      val dt = I.dtype data
      val rops = getRingOps (opName, dt)
      val nx = checkRank1 (opName, "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, opName ^ ": x length mismatch") else ()
      val out = initVecOut (opName, dt, rops, n, beta, y)
      val addOp = #add rops
      val mulOp = #mul rops
      val pVec = I.toVector data
      val xVec = I.toVector x
      val () =
        if n = 0 orelse isScalarZero (dt, rops, alpha) then ()
        else
          case uplo of
            Upper =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val temp1 = mulOp (alpha, Vector.sub (xVec, j))
                      fun loopI (i, acc2) =
                        if i >= j then acc2
                        else
                          let
                            val aij = Vector.sub (pVec, packUpperIdx (i, j))
                            val aji = if isHerm then conjElem (dt, aij) else aij
                          in
                            Array.update (out, i, addOp (Array.sub (out, i), mulOp (temp1, aij)));
                            loopI (i + 1, addOp (acc2, mulOp (aji, Vector.sub (xVec, i))))
                          end
                      val acc2 = loopI (0, #zero rops)
                      val d0 = Vector.sub (pVec, packUpperIdx (j, j))
                      val d = if isHerm then realPartElem (dt, d0) else d0
                    in
                      Array.update (out, j, addOp (Array.sub (out, j), addOp (mulOp (temp1, d), mulOp (alpha, acc2))));
                      loopJ (j + 1)
                    end
              in loopJ 0 end
          | Lower =>
              let
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val temp1 = mulOp (alpha, Vector.sub (xVec, j))
                      val d0 = Vector.sub (pVec, packLowerIdx (n, j, j))
                      val d = if isHerm then realPartElem (dt, d0) else d0
                      val () = Array.update (out, j, addOp (Array.sub (out, j), mulOp (temp1, d)))
                      fun loopI (i, acc2) =
                        if i >= n then acc2
                        else
                          let
                            val aij = Vector.sub (pVec, packLowerIdx (n, i, j))
                            val aji = if isHerm then conjElem (dt, aij) else aij
                          in
                            Array.update (out, i, addOp (Array.sub (out, i), mulOp (temp1, aij)));
                            loopI (i + 1, addOp (acc2, mulOp (aji, Vector.sub (xVec, i))))
                          end
                      val acc2 = loopI (j + 1, #zero rops)
                    in
                      Array.update (out, j, addOp (Array.sub (out, j), mulOp (alpha, acc2)));
                      loopJ (j + 1)
                    end
              in loopJ 0 end
    in
      I.fromList dt ([n], Array.foldr op :: [] out)
    end

  fun spmv {alpha, ap, x, beta, y} = symOrHermPackedMv ("spmv", false, alpha, ap, x, beta, y)
  fun hpmv {alpha, ap, x, beta, y} = symOrHermPackedMv ("hpmv", true, alpha, ap, x, beta, y)

  fun tpmv {trans : trans, diag : diag} (ap : 'a packed, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, data} = ap
      val () = checkPacked ("tpmv", ap)
      val () = checkSameDtype ("tpmv", data, x)
      val dt = I.dtype data
      val rops = getRingOps ("tpmv", dt)
      val nx = checkRank1 ("tpmv", "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "tpmv: x length mismatch") else ()
      val addOp = #add rops
      val mulOp = #mul rops
      val isUnit = case diag of UnitDiag => true | NonUnit => false
      val isConj = case trans of ConjTrans => true | _ => false
      val pVec = I.toVector data
      val xVec = I.toVector x
      fun getP idx =
        let val v = Vector.sub (pVec, idx)
        in if isConj then conjElem (dt, v) else v end
      val out = Array.array (n, #zero rops)
      val () =
        if n = 0 then ()
        else
          case (uplo, trans) of
            (Upper, NoTrans) =>
              let
                fun loopI i = if i >= n then () else
                  let
                    val dTerm = if isUnit then Vector.sub (xVec, i) else mulOp (getP (packUpperIdx (i, i)), Vector.sub (xVec, i))
                    fun loopJ (j, acc) = if j >= n then acc else loopJ (j + 1, addOp (acc, mulOp (getP (packUpperIdx (i, j)), Vector.sub (xVec, j))))
                  in Array.update (out, i, loopJ (i + 1, dTerm)); loopI (i + 1) end
              in loopI 0 end
          | (Lower, NoTrans) =>
              let
                fun loopI i = if i >= n then () else
                  let
                    val dTerm = if isUnit then Vector.sub (xVec, i) else mulOp (getP (packLowerIdx (n, i, i)), Vector.sub (xVec, i))
                    fun loopJ (j, acc) = if j >= i then acc else loopJ (j + 1, addOp (acc, mulOp (getP (packLowerIdx (n, i, j)), Vector.sub (xVec, j))))
                  in Array.update (out, i, loopJ (0, dTerm)); loopI (i + 1) end
              in loopI 0 end
          | (Upper, _) =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val dTerm = if isUnit then Vector.sub (xVec, j) else mulOp (getP (packUpperIdx (j, j)), Vector.sub (xVec, j))
                    fun loopI (i, acc) = if i >= j then acc else loopI (i + 1, addOp (acc, mulOp (getP (packUpperIdx (i, j)), Vector.sub (xVec, i))))
                  in Array.update (out, j, loopI (0, dTerm)); loopJ (j + 1) end
              in loopJ 0 end
          | (Lower, _) =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val dTerm = if isUnit then Vector.sub (xVec, j) else mulOp (getP (packLowerIdx (n, j, j)), Vector.sub (xVec, j))
                    fun loopI (i, acc) = if i >= n then acc else loopI (i + 1, addOp (acc, mulOp (getP (packLowerIdx (n, i, j)), Vector.sub (xVec, i))))
                  in Array.update (out, j, loopI (j + 1, dTerm)); loopJ (j + 1) end
              in loopJ 0 end
    in
      I.fromList dt ([n], Array.foldr op :: [] out)
    end

  fun tpsv {trans : trans, diag : diag} (ap : 'a packed, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, data} = ap
      val () = checkPacked ("tpsv", ap)
      val () = checkSameDtype ("tpsv", data, x)
      val dt = I.dtype data
      val fops = getFieldOps ("tpsv", dt)
      val rops = #ring fops
      val nx = checkRank1 ("tpsv", "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "tpsv: x length mismatch") else ()
      val subOp = #sub rops
      val mulOp = #mul rops
      val divOp = #div fops
      val isUnit = case diag of UnitDiag => true | NonUnit => false
      val isConj = case trans of ConjTrans => true | _ => false
      val pVec = I.toVector data
      val xVec = I.toVector x
      fun getP idx =
        let val v = Vector.sub (pVec, idx)
        in if isConj then conjElem (dt, v) else v end
      fun checkNz d =
        if isScalarZero (dt, rops, d) then
          TensorError.fail (TensorError.SingularMatrix, "tpsv: zero diagonal entry")
        else d
      val out = Array.tabulate (n, fn i => Vector.sub (xVec, i))
      val () =
        if n = 0 then ()
        else
          case (uplo, trans) of
            (Upper, NoTrans) =>
              let
                fun loopJ j = if j < 0 then () else
                  let
                    val xj = if isUnit then Array.sub (out, j) else divOp (Array.sub (out, j), checkNz (getP (packUpperIdx (j, j))))
                    val () = Array.update (out, j, xj)
                    fun loopI i = if i >= j then () else
                      (Array.update (out, i, subOp (Array.sub (out, i), mulOp (xj, getP (packUpperIdx (i, j))))); loopI (i + 1))
                  in loopI 0; loopJ (j - 1) end
              in loopJ (n - 1) end
          | (Lower, NoTrans) =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val xj = if isUnit then Array.sub (out, j) else divOp (Array.sub (out, j), checkNz (getP (packLowerIdx (n, j, j))))
                    val () = Array.update (out, j, xj)
                    fun loopI i = if i >= n then () else
                      (Array.update (out, i, subOp (Array.sub (out, i), mulOp (xj, getP (packLowerIdx (n, i, j))))); loopI (i + 1))
                  in loopI (j + 1); loopJ (j + 1) end
              in loopJ 0 end
          | (Upper, _) =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    fun loopI (i, acc) = if i >= j then acc else
                      loopI (i + 1, subOp (acc, mulOp (getP (packUpperIdx (i, j)), Array.sub (out, i))))
                    val rhs = loopI (0, Array.sub (out, j))
                    val xj = if isUnit then rhs else divOp (rhs, checkNz (getP (packUpperIdx (j, j))))
                  in Array.update (out, j, xj); loopJ (j + 1) end
              in loopJ 0 end
          | (Lower, _) =>
              let
                fun loopJ j = if j < 0 then () else
                  let
                    fun loopI (i, acc) = if i >= n then acc else
                      loopI (i + 1, subOp (acc, mulOp (getP (packLowerIdx (n, i, j)), Array.sub (out, i))))
                    val rhs = loopI (j + 1, Array.sub (out, j))
                    val xj = if isUnit then rhs else divOp (rhs, checkNz (getP (packLowerIdx (n, j, j))))
                  in Array.update (out, j, xj); loopJ (j - 1) end
              in loopJ (n - 1) end
    in
      I.fromList dt ([n], Array.foldr op :: [] out)
    end

  fun spr {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} : 'a packed =
    let
      val {uplo, n, data} = ap
      val () = checkPacked ("spr", ap)
      val () = checkSameDtype ("spr", data, x)
      val dt = I.dtype data
      val rops = getRingOps ("spr", dt)
      val nx = checkRank1 ("spr", "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "spr: x length mismatch") else ()
      val len = (n * (n + 1)) div 2
      val pVec = I.toVector data
      val xVec = I.toVector x
      val out = Array.tabulate (len, fn i => Vector.sub (pVec, i))
      val addOp = #add rops
      val mulOp = #mul rops
      val () =
        if n = 0 orelse isScalarZero (dt, rops, alpha) then ()
        else
          case uplo of
            Upper =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val tx = mulOp (alpha, Vector.sub (xVec, j))
                    fun loopI i = if i > j then () else
                      let val k = packUpperIdx (i, j)
                      in Array.update (out, k, addOp (Array.sub (out, k), mulOp (Vector.sub (xVec, i), tx))); loopI (i + 1) end
                  in loopI 0; loopJ (j + 1) end
              in loopJ 0 end
          | Lower =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val tx = mulOp (alpha, Vector.sub (xVec, j))
                    fun loopI i = if i >= n then () else
                      let val k = packLowerIdx (n, i, j)
                      in Array.update (out, k, addOp (Array.sub (out, k), mulOp (Vector.sub (xVec, i), tx))); loopI (i + 1) end
                  in loopI j; loopJ (j + 1) end
              in loopJ 0 end
    in
      {uplo = uplo, n = n, data = I.fromList dt ([len], Array.foldr op :: [] out)}
    end

  fun hpr {alpha : real, x : 'a Tensor.t, ap : 'a packed} : 'a packed =
    let
      val {uplo, n, data} = ap
      val () = checkPacked ("hpr", ap)
      val () = checkSameDtype ("hpr", data, x)
      val dt = I.dtype data
      val rops = getRingOps ("hpr", dt)
      val toScalar =
        case D.fromRealOpt dt of
          SOME f => f
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "hpr: unsupported dtype " ^ D.name dt)
      val nx = checkRank1 ("hpr", "x", x)
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "hpr: x length mismatch") else ()
      val len = (n * (n + 1)) div 2
      val pVec = I.toVector data
      val xVec = I.toVector x
      val out = Array.tabulate (len, fn i => Vector.sub (pVec, i))
      val addOp = #add rops
      val mulOp = #mul rops
      val aSc = toScalar alpha
      val () =
        if n = 0 orelse Real.== (alpha, 0.0) then ()
        else
          case uplo of
            Upper =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val tx = mulOp (aSc, conjElem (dt, Vector.sub (xVec, j)))
                    fun loopI i = if i >= j then () else
                      let val k = packUpperIdx (i, j)
                      in Array.update (out, k, addOp (Array.sub (out, k), mulOp (Vector.sub (xVec, i), tx))); loopI (i + 1) end
                    val () = loopI 0
                    val kd = packUpperIdx (j, j)
                    val dUpd = addOp (realPartElem (dt, Array.sub (out, kd)), realPartElem (dt, mulOp (Vector.sub (xVec, j), tx)))
                  in Array.update (out, kd, dUpd); loopJ (j + 1) end
              in loopJ 0 end
          | Lower =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val tx = mulOp (aSc, conjElem (dt, Vector.sub (xVec, j)))
                    val kd = packLowerIdx (n, j, j)
                    val dUpd = addOp (realPartElem (dt, Array.sub (out, kd)), realPartElem (dt, mulOp (Vector.sub (xVec, j), tx)))
                    val () = Array.update (out, kd, dUpd)
                    fun loopI i = if i >= n then () else
                      let val k = packLowerIdx (n, i, j)
                      in Array.update (out, k, addOp (Array.sub (out, k), mulOp (Vector.sub (xVec, i), tx))); loopI (i + 1) end
                  in loopI (j + 1); loopJ (j + 1) end
              in loopJ 0 end
    in
      {uplo = uplo, n = n, data = I.fromList dt ([len], Array.foldr op :: [] out)}
    end

  fun spr2 {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} : 'a packed =
    let
      val {uplo, n, data} = ap
      val () = checkPacked ("spr2", ap)
      val () = checkSameDtype ("spr2", data, x)
      val () = checkSameDtype ("spr2", data, y)
      val dt = I.dtype data
      val rops = getRingOps ("spr2", dt)
      val nx = checkRank1 ("spr2", "x", x)
      val ny = checkRank1 ("spr2", "y", y)
      val () = if nx <> n orelse ny <> n then TensorError.fail (TensorError.ShapeMismatch, "spr2: vector length mismatch") else ()
      val len = (n * (n + 1)) div 2
      val pVec = I.toVector data
      val xVec = I.toVector x
      val yVec = I.toVector y
      val out = Array.tabulate (len, fn i => Vector.sub (pVec, i))
      val addOp = #add rops
      val mulOp = #mul rops
      val () =
        if n = 0 orelse isScalarZero (dt, rops, alpha) then ()
        else
          case uplo of
            Upper =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val t1 = mulOp (alpha, Vector.sub (yVec, j))
                    val t2 = mulOp (alpha, Vector.sub (xVec, j))
                    fun loopI i = if i > j then () else
                      let val k = packUpperIdx (i, j)
                          val upd = addOp (mulOp (Vector.sub (xVec, i), t1), mulOp (Vector.sub (yVec, i), t2))
                      in Array.update (out, k, addOp (Array.sub (out, k), upd)); loopI (i + 1) end
                  in loopI 0; loopJ (j + 1) end
              in loopJ 0 end
          | Lower =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val t1 = mulOp (alpha, Vector.sub (yVec, j))
                    val t2 = mulOp (alpha, Vector.sub (xVec, j))
                    fun loopI i = if i >= n then () else
                      let val k = packLowerIdx (n, i, j)
                          val upd = addOp (mulOp (Vector.sub (xVec, i), t1), mulOp (Vector.sub (yVec, i), t2))
                      in Array.update (out, k, addOp (Array.sub (out, k), upd)); loopI (i + 1) end
                  in loopI j; loopJ (j + 1) end
              in loopJ 0 end
    in
      {uplo = uplo, n = n, data = I.fromList dt ([len], Array.foldr op :: [] out)}
    end

  fun hpr2 {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} : 'a packed =
    let
      val {uplo, n, data} = ap
      val () = checkPacked ("hpr2", ap)
      val () = checkSameDtype ("hpr2", data, x)
      val () = checkSameDtype ("hpr2", data, y)
      val dt = I.dtype data
      val rops = getRingOps ("hpr2", dt)
      val nx = checkRank1 ("hpr2", "x", x)
      val ny = checkRank1 ("hpr2", "y", y)
      val () = if nx <> n orelse ny <> n then TensorError.fail (TensorError.ShapeMismatch, "hpr2: vector length mismatch") else ()
      val len = (n * (n + 1)) div 2
      val pVec = I.toVector data
      val xVec = I.toVector x
      val yVec = I.toVector y
      val out = Array.tabulate (len, fn i => Vector.sub (pVec, i))
      val addOp = #add rops
      val mulOp = #mul rops
      val cAlpha = conjElem (dt, alpha)
      val () =
        if n = 0 orelse isScalarZero (dt, rops, alpha) then ()
        else
          case uplo of
            Upper =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val t1 = mulOp (alpha, conjElem (dt, Vector.sub (yVec, j)))
                    val t2 = mulOp (cAlpha, conjElem (dt, Vector.sub (xVec, j)))
                    fun loopI i = if i >= j then () else
                      let val k = packUpperIdx (i, j)
                          val upd = addOp (mulOp (Vector.sub (xVec, i), t1), mulOp (Vector.sub (yVec, i), t2))
                      in Array.update (out, k, addOp (Array.sub (out, k), upd)); loopI (i + 1) end
                    val () = loopI 0
                    val kd = packUpperIdx (j, j)
                    val updD = addOp (mulOp (Vector.sub (xVec, j), t1), mulOp (Vector.sub (yVec, j), t2))
                  in Array.update (out, kd, addOp (realPartElem (dt, Array.sub (out, kd)), realPartElem (dt, updD))); loopJ (j + 1) end
              in loopJ 0 end
          | Lower =>
              let
                fun loopJ j = if j >= n then () else
                  let
                    val t1 = mulOp (alpha, conjElem (dt, Vector.sub (yVec, j)))
                    val t2 = mulOp (cAlpha, conjElem (dt, Vector.sub (xVec, j)))
                    val kd = packLowerIdx (n, j, j)
                    val updD = addOp (mulOp (Vector.sub (xVec, j), t1), mulOp (Vector.sub (yVec, j), t2))
                    val () = Array.update (out, kd, addOp (realPartElem (dt, Array.sub (out, kd)), realPartElem (dt, updD)))
                    fun loopI i = if i >= n then () else
                      let val k = packLowerIdx (n, i, j)
                          val upd = addOp (mulOp (Vector.sub (xVec, i), t1), mulOp (Vector.sub (yVec, i), t2))
                      in Array.update (out, k, addOp (Array.sub (out, k), upd)); loopI (i + 1) end
                  in loopI (j + 1); loopJ (j + 1) end
              in loopJ 0 end
    in
      {uplo = uplo, n = n, data = I.fromList dt ([len], Array.foldr op :: [] out)}
    end

  (* ---- Extended-Precision BLAS & Support Operations (`F16`) ---- *)

  datatype acc_prec = PrecDouble | PrecExact
  datatype mat_norm_kind = MatNormFro | MatNormOne | MatNormInf | MatNormMax

  fun dotEx {prec : acc_prec} (x : Tensor.f64, y : Tensor.f64) : real =
    let
      val nx = checkRank1 ("dotEx", "x", x)
      val ny = checkRank1 ("dotEx", "y", y)
      val () = if nx <> ny then TensorError.fail (TensorError.ShapeMismatch, "dotEx: vector length mismatch") else ()
      val xv = I.toRealVector x
      val yv = I.toRealVector y
    in
      case prec of
        PrecDouble => DotAcc.dot2 (xv, yv)
      | PrecExact => DotAcc.dotExact (xv, yv)
    end

  fun dotComplexEx {conj : bool, prec : acc_prec} (x : Tensor.c128, y : Tensor.c128) : TensorDtype.complex128 =
    let
      val nx = checkRank1 ("dotComplexEx", "x", x)
      val ny = checkRank1 ("dotComplexEx", "y", y)
      val () = if nx <> ny then TensorError.fail (TensorError.ShapeMismatch, "dotComplexEx: vector length mismatch") else ()
      val xv = I.toVector x
      val yv = I.toVector y
    in
      case (conj, prec) of
        (false, PrecDouble) => DotAcc.complexDot2 (xv, yv)
      | (true, PrecDouble) => DotAcc.complexDotConj2 (xv, yv)
      | (false, PrecExact) => DotAcc.complexDotExact (xv, yv)
      | (true, PrecExact) => DotAcc.complexDotExact (Vector.map c128Conj xv, yv)
    end

  fun gemvEx {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64,
              beta : real, y : Tensor.f64 option, prec : acc_prec} : Tensor.f64 =
    let
      val (m, n) = checkRank2 ("gemvEx", "a", a)
      val nx = checkRank1 ("gemvEx", "x", x)
      val (outLen, inLen) = case trans of NoTrans => (m, n) | _ => (n, m)
      val () = if nx <> inLen then TensorError.fail (TensorError.ShapeMismatch, "gemvEx: x length mismatch") else ()
      val yvOpt =
        case y of
          NONE => NONE
        | SOME y0 =>
            let
              val ny = checkRank1 ("gemvEx", "y", y0)
              val () = if ny <> outLen then TensorError.fail (TensorError.ShapeMismatch, "gemvEx: y length mismatch") else ()
            in SOME (I.toRealVector y0) end
      val aVec = I.toRealVector a
      val xVec = I.toRealVector x
      fun getA (i, j) =
        case trans of
          NoTrans => RealVector.sub (aVec, i * n + j)
        | _ => RealVector.sub (aVec, j * n + i)
      val out = RealVector.tabulate (outLen, fn i =>
        let
          val rowVec = RealVector.tabulate (inLen, fn j => alpha * getA (i, j))
          val d =
            case prec of
              PrecDouble => DotAcc.dot2 (rowVec, xVec)
            | PrecExact => DotAcc.dotExact (rowVec, xVec)
        in
          case yvOpt of
            NONE => d
          | SOME yv =>
              if Real.== (beta, 0.0) then d
              else
                let
                  val by = beta * RealVector.sub (yv, i)
                in
                  case prec of
                    PrecDouble => DotAcc.dotAdd2 (by, rowVec, xVec)
                  | PrecExact =>
                      let
                        val extRow = RealVector.tabulate (inLen + 1, fn j =>
                          if j < inLen then alpha * getA (i, j) else beta)
                        val extX = RealVector.tabulate (inLen + 1, fn j =>
                          if j < inLen then RealVector.sub (xVec, j) else RealVector.sub (yv, i))
                      in
                        DotAcc.dotExact (extRow, extX)
                      end
                end
        end)
    in
      I.fromRealVector ([outLen], out)
    end

  fun gemvComplexEx {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128,
                     beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} : Tensor.c128 =
    let
      val (m, n) = checkRank2 ("gemvComplexEx", "a", a)
      val nx = checkRank1 ("gemvComplexEx", "x", x)
      val (outLen, inLen) = case trans of NoTrans => (m, n) | _ => (n, m)
      val () = if nx <> inLen then TensorError.fail (TensorError.ShapeMismatch, "gemvComplexEx: x length mismatch") else ()
      val yvOpt =
        case y of
          NONE => NONE
        | SOME y0 =>
            let
              val ny = checkRank1 ("gemvComplexEx", "y", y0)
              val () = if ny <> outLen then TensorError.fail (TensorError.ShapeMismatch, "gemvComplexEx: y length mismatch") else ()
            in SOME (I.toVector y0) end
      val aVec = I.toVector a
      val xVec = I.toVector x
      fun cMul ({re = r1, im = i1}, {re = r2, im = i2}) : TensorDtype.complex128 =
        {re = r1 * r2 - i1 * i2, im = r1 * i2 + i1 * r2}
      fun cAdd ({re = r1, im = i1}, {re = r2, im = i2}) : TensorDtype.complex128 =
        {re = r1 + r2, im = i1 + i2}
      fun getA (i, j) =
        case trans of
          NoTrans => Vector.sub (aVec, i * n + j)
        | Trans => Vector.sub (aVec, j * n + i)
        | ConjTrans => c128Conj (Vector.sub (aVec, j * n + i))
      val resList = List.tabulate (outLen, fn i =>
        let
          val rowVec = Vector.tabulate (inLen, fn j => cMul (alpha, getA (i, j)))
          val d =
            case prec of
              PrecDouble => DotAcc.complexDot2 (rowVec, xVec)
            | PrecExact => DotAcc.complexDotExact (rowVec, xVec)
        in
          case yvOpt of
            NONE => d
          | SOME yv =>
              if Real.== (#re beta, 0.0) andalso Real.== (#im beta, 0.0) then d
              else
                case prec of
                  PrecDouble => cAdd (d, cMul (beta, Vector.sub (yv, i)))
                | PrecExact =>
                    let
                      val extRow = Vector.tabulate (inLen + 1, fn j =>
                        if j < inLen then cMul (alpha, getA (i, j)) else beta)
                      val extX = Vector.tabulate (inLen + 1, fn j =>
                        if j < inLen then Vector.sub (xVec, j) else Vector.sub (yv, i))
                    in
                      DotAcc.complexDotExact (extRow, extX)
                    end
        end)
    in
      I.fromList TensorDtype.c128 ([outLen], resList)
    end

  fun geNorm (kind : mat_norm_kind) (a : 'a Tensor.t) : real =
    let
      val (m, n) = checkRank2 ("geNorm", "a", a)
      val dt = I.dtype a
      val id = D.id dt
      val magOf : 'a -> real =
        if D.isComplex id then
          case D.toC128Opt dt of
            SOME f => (fn v => let val {re, im} = f v in cHypot (re, im) end)
          | NONE => TensorError.fail (TensorError.UnsupportedDtype, "geNorm: unsupported dtype " ^ D.name dt)
        else
          case D.toRealOpt dt of
            SOME f => (fn v => Real.abs (f v))
          | NONE => TensorError.fail (TensorError.UnsupportedDtype, "geNorm: unsupported dtype " ^ D.name dt)
    in
      if m = 0 orelse n = 0 then 0.0
      else
        let
          val av = I.toVector a
          fun getMag (i, j) = magOf (Vector.sub (av, i * n + j))
        in
          case kind of
            MatNormMax =>
              let
                fun lp (idx, mx) =
                  if idx >= m * n then mx
                  else
                    let val v = magOf (Vector.sub (av, idx))
                    in if Real.isNan v then v else lp (idx + 1, Real.max (mx, v)) end
              in lp (0, 0.0) end
          | MatNormInf =>
              let
                fun rowLoop (i, best) =
                  if i >= m then best
                  else
                    let
                      fun colLoop (j, s) = if j >= n then s else colLoop (j + 1, s + getMag (i, j))
                      val rs = colLoop (0, 0.0)
                    in if Real.isNan rs then rs else rowLoop (i + 1, Real.max (best, rs)) end
              in rowLoop (0, 0.0) end
          | MatNormOne =>
              let
                fun colLoop (j, best) =
                  if j >= n then best
                  else
                    let
                      fun rowLoop (i, s) = if i >= m then s else rowLoop (i + 1, s + getMag (i, j))
                      val cs = rowLoop (0, 0.0)
                    in if Real.isNan cs then cs else colLoop (j + 1, Real.max (best, cs)) end
              in colLoop (0, 0.0) end
          | MatNormFro =>
              let
                val mx =
                  let
                    fun lp (idx, b) =
                      if idx >= m * n then b
                      else
                        let val v = magOf (Vector.sub (av, idx))
                        in if Real.isNan v then v else lp (idx + 1, Real.max (b, v)) end
                  in lp (0, 0.0) end
              in
                if Real.isNan mx orelse not (Real.isFinite mx) orelse Real.== (mx, 0.0) then mx
                else
                  let
                    fun lp (idx, acc) =
                      if idx >= m * n then acc
                      else
                        let val r = magOf (Vector.sub (av, idx)) / mx
                        in lp (idx + 1, acc + r * r) end
                  in mx * Math.sqrt (lp (0, 0.0)) end
              end
        end
    end

  fun geScale {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} : 'a Tensor.t =
    let
      val (m, n) = checkRank2 ("geScale", "a", a)
      val dt = I.dtype a
      val rops = getRingOps ("geScale", dt)
      val addOp = #add rops
      val mulOp = #mul rops
      val av = I.toVector a
    in
      case b of
        NONE =>
          I.fromList dt ([m, n], List.tabulate (m * n, fn i => mulOp (alpha, Vector.sub (av, i))))
      | SOME b0 =>
          let
            val () = checkSameDtype ("geScale", a, b0)
            val (mb, nb) = checkRank2 ("geScale", "b", b0)
            val () = if mb <> m orelse nb <> n then TensorError.fail (TensorError.ShapeMismatch, "geScale: shape mismatch") else ()
            val bv = I.toVector b0
          in
            I.fromList dt ([m, n], List.tabulate (m * n, fn i =>
              addOp (mulOp (alpha, Vector.sub (av, i)), mulOp (beta, Vector.sub (bv, i)))))
          end
    end

  fun geScaleDiag {side : side, d : 'a Tensor.t, a : 'a Tensor.t} : 'a Tensor.t =
    let
      val () = checkSameDtype ("geScaleDiag", d, a)
      val (m, n) = checkRank2 ("geScaleDiag", "a", a)
      val nd = checkRank1 ("geScaleDiag", "d", d)
      val dt = I.dtype a
      val rops = getRingOps ("geScaleDiag", dt)
      val mulOp = #mul rops
      val () =
        case side of
          Left => if nd <> m then TensorError.fail (TensorError.ShapeMismatch, "geScaleDiag Left: d length <> m") else ()
        | Right => if nd <> n then TensorError.fail (TensorError.ShapeMismatch, "geScaleDiag Right: d length <> n") else ()
      val av = I.toVector a
      val dv = I.toVector d
    in
      I.fromList dt ([m, n], List.tabulate (m * n, fn idx =>
        let
          val i = idx div n
          val j = idx mod n
          val di = case side of Left => Vector.sub (dv, i) | Right => Vector.sub (dv, j)
        in
          mulOp (di, Vector.sub (av, idx))
        end))
    end

  fun intSum (x : Tensor.i64) : Int64.int =
    let
      val n = checkRank1 ("intSum", "x", x)
      val xv = I.toVector x
      fun lp (i, acc) = if i >= n then acc else lp (i + 1, Int64.+ (acc, Vector.sub (xv, i)))
    in
      lp (0, Int64.fromInt 0)
    end

  fun intAsum (x : Tensor.i64) : Int64.int =
    let
      val n = checkRank1 ("intAsum", "x", x)
      val xv = I.toVector x
      fun lp (i, acc) = if i >= n then acc else lp (i + 1, Int64.+ (acc, Int64.abs (Vector.sub (xv, i))))
    in
      lp (0, Int64.fromInt 0)
    end

  fun intMaxVal (x : Tensor.i64) : {index : int, value : Int64.int} =
    let
      val n = checkRank1 ("intMaxVal", "x", x)
      val () = if n = 0 then TensorError.fail (TensorError.InvalidShape, "intMaxVal: empty vector") else ()
      val xv = I.toVector x
      fun lp (i, bi, bv) =
        if i >= n then {index = bi, value = bv}
        else
          let val v = Vector.sub (xv, i)
          in if Int64.> (v, bv) then lp (i + 1, i, v) else lp (i + 1, bi, bv) end
    in
      lp (1, 0, Vector.sub (xv, 0))
    end

  fun intMinVal (x : Tensor.i64) : {index : int, value : Int64.int} =
    let
      val n = checkRank1 ("intMinVal", "x", x)
      val () = if n = 0 then TensorError.fail (TensorError.InvalidShape, "intMinVal: empty vector") else ()
      val xv = I.toVector x
      fun lp (i, bi, bv) =
        if i >= n then {index = bi, value = bv}
        else
          let val v = Vector.sub (xv, i)
          in if Int64.< (v, bv) then lp (i + 1, i, v) else lp (i + 1, bi, bv) end
    in
      lp (1, 0, Vector.sub (xv, 0))
    end

  fun intIamax (x : Tensor.i64) : int =
    let
      val n = checkRank1 ("intIamax", "x", x)
      val () = if n = 0 then TensorError.fail (TensorError.InvalidShape, "intIamax: empty vector") else ()
      val xv = I.toVector x
      fun lp (i, bi, bv) =
        if i >= n then bi
        else
          let val v = Int64.abs (Vector.sub (xv, i))
          in if Int64.> (v, bv) then lp (i + 1, i, v) else lp (i + 1, bi, bv) end
    in
      lp (1, 0, Int64.abs (Vector.sub (xv, 0)))
    end

  fun intDot (x : Tensor.i64, y : Tensor.i64) : Int64.int =
    let
      val nx = checkRank1 ("intDot", "x", x)
      val ny = checkRank1 ("intDot", "y", y)
      val () = if nx <> ny then TensorError.fail (TensorError.ShapeMismatch, "intDot: vector length mismatch") else ()
      val xv = I.toVector x
      val yv = I.toVector y
      fun lp (i, acc) =
        if i >= nx then acc
        else lp (i + 1, Int64.+ (acc, Int64.* (Vector.sub (xv, i), Vector.sub (yv, i))))
    in
      lp (0, Int64.fromInt 0)
    end

  fun intAxpy {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} : Tensor.i64 =
    let
      val nx = checkRank1 ("intAxpy", "x", x)
      val ny = checkRank1 ("intAxpy", "y", y)
      val () = if nx <> ny then TensorError.fail (TensorError.ShapeMismatch, "intAxpy: vector length mismatch") else ()
      val xv = I.toVector x
      val yv = I.toVector y
    in
      I.fromList TensorDtype.i64 ([nx], List.tabulate (nx, fn i =>
        Int64.+ (Int64.* (alpha, Vector.sub (xv, i)), Vector.sub (yv, i))))
    end

  fun intScal (alpha : Int64.int, x : Tensor.i64) : Tensor.i64 =
    let
      val nx = checkRank1 ("intScal", "x", x)
      val xv = I.toVector x
    in
      I.fromList TensorDtype.i64 ([nx], List.tabulate (nx, fn i => Int64.* (alpha, Vector.sub (xv, i))))
    end
end
