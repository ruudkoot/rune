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

  fun currentBackend () : backend = !activeBackend
  fun registerBackend (b : backend) : unit = activeBackend := b

  fun withBackend (b : backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeBackend
      val () = activeBackend := b
      val res = f () handle ex => (activeBackend := prev; raise ex)
    in
      activeBackend := prev;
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

  val mcBlock : int = 64
  val kcBlock : int = 64
  val ncBlock : int = 64

  (* 1. F64 DGEMM *)
  fun scaleC64 (cArr : RealArray.array, m : int, n : int, cOff : int, cs0 : int, cs1 : int, beta : real) : unit =
    if Real.== (beta, 1.0) then ()
    else if Real.== (beta, 0.0) then
      let
        fun row i =
          if i >= m then ()
          else
            let
              val rb = cOff + i * cs0
              fun col j = if j >= n then () else (RealArray.update (cArr, rb + j * cs1, 0.0); col (j + 1))
            in col 0; row (i + 1) end
      in row 0 end
    else
      let
        fun row i =
          if i >= m then ()
          else
            let
              val rb = cOff + i * cs0
              fun col j =
                if j >= n then ()
                else let val p = rb + j * cs1
                     in RealArray.update (cArr, p, beta * RealArray.sub (cArr, p)); col (j + 1) end
            in col 0; row (i + 1) end
      in row 0 end

  fun pureDgemm (transA : trans, transB : trans,
                 m : int, n : int, k : int,
                 alpha : real,
                 aVec : RealVector.vector, aOff : int, sa0 : int, sa1 : int,
                 bVec : RealVector.vector, bOff : int, sb0 : int, sb1 : int,
                 beta : real,
                 cArr : RealArray.array, cOff : int, sc0 : int, sc1 : int) : unit =
    if m = 0 orelse n = 0 then ()
    else if k = 0 orelse Real.== (alpha, 0.0) then
      scaleC64 (cArr, m, n, cOff, sc0, sc1, beta)
    else
      let
        val (rsA, csA) = case transA of NoTrans => (sa0, sa1) | _ => (sa1, sa0)
        val (rsB, csB) = case transB of NoTrans => (sb0, sb1) | _ => (sb1, sb0)
        val flops = IntInf.* (IntInf.fromInt m, IntInf.* (IntInf.fromInt n, IntInf.fromInt k))
      in
        if IntInf.<= (flops, IntInf.fromInt 512) then
          let
            val () = scaleC64 (cArr, m, n, cOff, sc0, sc1, beta)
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
                        fun dotLoop (p, acc) =
                          if p >= k then acc
                          else dotLoop (p + 1, acc + RealVector.sub (aVec, ab + p * csA)
                                                    * RealVector.sub (bVec, bb + p * rsB))
                        val cp = cb + j * sc1
                      in
                        RealArray.update (cArr, cp, RealArray.sub (cArr, cp) + alpha * dotLoop (0, 0.0));
                        col (j + 1)
                      end
                in col 0; row (i + 1) end
          in
            row 0
          end
        else
          let
            val () = scaleC64 (cArr, m, n, cOff, sc0, sc1, beta)
            val packA = RealArray.array (mcBlock * kcBlock, 0.0)
            val packB = RealArray.array (kcBlock * ncBlock, 0.0)

            fun doPackB (pc : int, kb : int, jc : int, nb : int) : unit =
              let
                fun strip j0 =
                  if j0 >= nb then ()
                  else
                    let
                      val base = (j0 div 4) * (kb * 4)
                      val c0 = jc + j0
                      val c1 = c0 + 1
                      val c2 = c0 + 2
                      val c3 = c0 + 3
                      val v1 = c1 < jc + nb
                      val v2 = c2 < jc + nb
                      val v3 = c3 < jc + nb
                      fun row p =
                        if p >= kb then ()
                        else
                          let
                            val rb = bOff + (pc + p) * rsB
                            val dp = base + p * 4
                          in
                            RealArray.update (packB, dp, RealVector.sub (bVec, rb + c0 * csB));
                            RealArray.update (packB, dp + 1, if v1 then RealVector.sub (bVec, rb + c1 * csB) else 0.0);
                            RealArray.update (packB, dp + 2, if v2 then RealVector.sub (bVec, rb + c2 * csB) else 0.0);
                            RealArray.update (packB, dp + 3, if v3 then RealVector.sub (bVec, rb + c3 * csB) else 0.0);
                            row (p + 1)
                          end
                    in
                      row 0;
                      strip (j0 + 4)
                    end
              in
                strip 0
              end

            fun doPackA (ic : int, mb : int, pc : int, kb : int) : unit =
              let
                fun strip i0 =
                  if i0 >= mb then ()
                  else
                    let
                      val base = (i0 div 4) * (kb * 4)
                      val r0 = ic + i0
                      val r1 = r0 + 1
                      val r2 = r0 + 2
                      val r3 = r0 + 3
                      val v1 = r1 < ic + mb
                      val v2 = r2 < ic + mb
                      val v3 = r3 < ic + mb
                      fun col p =
                        if p >= kb then ()
                        else
                          let
                            val cb = aOff + (pc + p) * csA
                            val dp = base + p * 4
                          in
                            RealArray.update (packA, dp, RealVector.sub (aVec, r0 * rsA + cb));
                            RealArray.update (packA, dp + 1, if v1 then RealVector.sub (aVec, r1 * rsA + cb) else 0.0);
                            RealArray.update (packA, dp + 2, if v2 then RealVector.sub (aVec, r2 * rsA + cb) else 0.0);
                            RealArray.update (packA, dp + 3, if v3 then RealVector.sub (aVec, r3 * rsA + cb) else 0.0);
                            col (p + 1)
                          end
                    in
                      col 0;
                      strip (i0 + 4)
                    end
              in
                strip 0
              end

            fun microKernel (kb : int, ap0 : int, bp0 : int, ciBase : int, mr : int, nr : int) : unit =
              let
                fun loop (p, ap, bp, c00, c01, c02, c03,
                                     c10, c11, c12, c13,
                                     c20, c21, c22, c23,
                                     c30, c31, c32, c33) =
                  if p >= kb then
                    (c00, c01, c02, c03, c10, c11, c12, c13,
                     c20, c21, c22, c23, c30, c31, c32, c33)
                  else
                    let
                      val a0 = RealArray.sub (packA, ap)
                      val a1 = RealArray.sub (packA, ap + 1)
                      val a2 = RealArray.sub (packA, ap + 2)
                      val a3 = RealArray.sub (packA, ap + 3)
                      val b0 = RealArray.sub (packB, bp)
                      val b1 = RealArray.sub (packB, bp + 1)
                      val b2 = RealArray.sub (packB, bp + 2)
                      val b3 = RealArray.sub (packB, bp + 3)
                    in
                      loop (p + 1, ap + 4, bp + 4,
                        c00 + a0 * b0, c01 + a0 * b1, c02 + a0 * b2, c03 + a0 * b3,
                        c10 + a1 * b0, c11 + a1 * b1, c12 + a1 * b2, c13 + a1 * b3,
                        c20 + a2 * b0, c21 + a2 * b1, c22 + a2 * b2, c23 + a2 * b3,
                        c30 + a3 * b0, c31 + a3 * b1, c32 + a3 * b2, c33 + a3 * b3)
                    end
                val (c00, c01, c02, c03,
                     c10, c11, c12, c13,
                     c20, c21, c22, c23,
                     c30, c31, c32, c33) =
                  loop (0, ap0, bp0, 0.0, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0)
                fun upd (ii, jj, v) =
                  let val pos = ciBase + ii * sc0 + jj * sc1
                  in RealArray.update (cArr, pos, RealArray.sub (cArr, pos) + alpha * v) end
              in
                if mr = 4 andalso nr = 4 andalso sc1 = 1 then
                  let
                    val r0 = ciBase
                    val r1 = ciBase + sc0
                    val r2 = ciBase + 2 * sc0
                    val r3 = ciBase + 3 * sc0
                  in
                    RealArray.update (cArr, r0, RealArray.sub (cArr, r0) + alpha * c00);
                    RealArray.update (cArr, r0 + 1, RealArray.sub (cArr, r0 + 1) + alpha * c01);
                    RealArray.update (cArr, r0 + 2, RealArray.sub (cArr, r0 + 2) + alpha * c02);
                    RealArray.update (cArr, r0 + 3, RealArray.sub (cArr, r0 + 3) + alpha * c03);
                    RealArray.update (cArr, r1, RealArray.sub (cArr, r1) + alpha * c10);
                    RealArray.update (cArr, r1 + 1, RealArray.sub (cArr, r1 + 1) + alpha * c11);
                    RealArray.update (cArr, r1 + 2, RealArray.sub (cArr, r1 + 2) + alpha * c12);
                    RealArray.update (cArr, r1 + 3, RealArray.sub (cArr, r1 + 3) + alpha * c13);
                    RealArray.update (cArr, r2, RealArray.sub (cArr, r2) + alpha * c20);
                    RealArray.update (cArr, r2 + 1, RealArray.sub (cArr, r2 + 1) + alpha * c21);
                    RealArray.update (cArr, r2 + 2, RealArray.sub (cArr, r2 + 2) + alpha * c22);
                    RealArray.update (cArr, r2 + 3, RealArray.sub (cArr, r2 + 3) + alpha * c23);
                    RealArray.update (cArr, r3, RealArray.sub (cArr, r3) + alpha * c30);
                    RealArray.update (cArr, r3 + 1, RealArray.sub (cArr, r3 + 1) + alpha * c31);
                    RealArray.update (cArr, r3 + 2, RealArray.sub (cArr, r3 + 2) + alpha * c32);
                    RealArray.update (cArr, r3 + 3, RealArray.sub (cArr, r3 + 3) + alpha * c33)
                  end
                else
                  (if mr > 0 then
                     (if nr > 0 then upd (0, 0, c00) else ();
                      if nr > 1 then upd (0, 1, c01) else ();
                      if nr > 2 then upd (0, 2, c02) else ();
                      if nr > 3 then upd (0, 3, c03) else ())
                   else ();
                   if mr > 1 then
                     (if nr > 0 then upd (1, 0, c10) else ();
                      if nr > 1 then upd (1, 1, c11) else ();
                      if nr > 2 then upd (1, 2, c12) else ();
                      if nr > 3 then upd (1, 3, c13) else ())
                   else ();
                   if mr > 2 then
                     (if nr > 0 then upd (2, 0, c20) else ();
                      if nr > 1 then upd (2, 1, c21) else ();
                      if nr > 2 then upd (2, 2, c22) else ();
                      if nr > 3 then upd (2, 3, c23) else ())
                   else ();
                   if mr > 3 then
                     (if nr > 0 then upd (3, 0, c30) else ();
                      if nr > 1 then upd (3, 1, c31) else ();
                      if nr > 2 then upd (3, 2, c32) else ();
                      if nr > 3 then upd (3, 3, c33) else ())
                   else ())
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
                                    val nr = Int.min (4, nb - j0)
                                    val bp0 = (j0 div 4) * (kb * 4)
                                    fun loopI0 i0 =
                                      if i0 >= mb then ()
                                      else
                                        let
                                          val mr = Int.min (4, mb - i0)
                                          val ap0 = (i0 div 4) * (kb * 4)
                                          val ciBase = cOff + (ic + i0) * sc0 + (jc + j0) * sc1
                                        in
                                          microKernel (kb, ap0, bp0, ciBase, mr, nr);
                                          loopI0 (i0 + 4)
                                        end
                                  in
                                    loopI0 0;
                                    loopJ0 (j0 + 4)
                                  end
                            in
                              loopJ0 0;
                              loopIc (ic + mcBlock)
                            end
                      in
                        loopIc 0;
                        loopPc (pc + kcBlock)
                      end
                in
                  loopPc 0;
                  loopJc (jc + ncBlock)
                end
          in
            loopJc 0
          end
      end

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
            scaleC64 (cReal, m, n, 0, n, 1, betaR)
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
            else
              let
                val aB = getBytesVec a
                val bB = getBytesVec b
                val cB = getBytesArr c
                val (aOff0, bOff0, cOff0) = (I.offset a, I.offset b, I.mutOffset c)
                val (rsA, csA) = case transA of NoTrans => (sa0, sa1) | _ => (sa1, sa0)
                val (rsB, csB) = case transB of NoTrans => (sb0, sb1) | _ => (sb1, sb0)
                val (ra, ca) = case I.shape a of [r, cc] => (r, cc) | _ => (0, 0)
                val (rb, cb) = case I.shape b of [r, cc] => (r, cc) | _ => (0, 0)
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
                val _ = (ra, ca, rb, cb)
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
            val betaZero = #eq rops (beta, z0)
            fun row i =
              if i >= m then ()
              else
                let
                  fun col j =
                    if j >= n then ()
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
                        val prodVal = mulOp (alpha, dotLoop (0, z0))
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
      if I.size x = 0 then ()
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
    Tensor.item (Tensor.norm {kind = Tensor.NormL2, axes = NONE, keepdims = false} x)

  fun asum (x : 'a Tensor.t) : real =
    let
      val dt = I.dtype x
      val id = D.id dt
      val n = I.size x
      val xv = I.toVector x
    in
      if D.isFloat id then
        let
          val toR = case D.toRealOpt dt of SOME f => f | NONE => fn _ => 0.0
          fun loop (i, acc) = if i >= n then acc else loop (i + 1, acc + Real.abs (toR (Vector.sub (xv, i))))
        in loop (0, 0.0) end
      else if D.isComplex id then
        let
          val toC = case D.toC128Opt dt of SOME f => f | NONE => fn _ => {re = 0.0, im = 0.0}
          fun loop (i, acc) =
            if i >= n then acc
            else let val {re, im} = toC (Vector.sub (xv, i))
                 in loop (i + 1, acc + Real.abs re + Real.abs im) end
        in loop (0, 0.0) end
      else
        TensorError.fail (TensorError.UnsupportedDtype, "asum: requires float or complex dtype")
    end

  fun iamax (x : 'a Tensor.t) : int =
    let
      val dt = I.dtype x
      val id = D.id dt
      val n = I.size x
      val () = if n = 0 then TensorError.fail (TensorError.InvalidShape, "iamax: empty tensor") else ()
      val xv = I.toVector x
      val mag : 'a -> real =
        if D.isFloat id then
          (case D.toRealOpt dt of SOME f => Real.abs o f | NONE => fn _ => 0.0)
        else if D.isComplex id then
          (case D.toC128Opt dt of SOME f => (fn v => let val {re, im} = f v in Real.abs re + Real.abs im end) | NONE => fn _ => 0.0)
        else
          TensorError.fail (TensorError.UnsupportedDtype, "iamax: requires float or complex dtype")
      fun loop (i, bestI, bestV) =
        if i >= n then bestI
        else
          let val m = mag (Vector.sub (xv, i))
          in if not (Real.isNan m) andalso m > bestV then loop (i + 1, i, m) else loop (i + 1, bestI, bestV) end
    in
      loop (1, 0, mag (Vector.sub (xv, 0)))
    end

  fun rotg (a : real, b : real) : {c : real, s : real, r : real, z : real} =
    let
      val aa = Real.abs a
      val bb = Real.abs b
      val roe = if aa > bb then a else b
      val scale = aa + bb
    in
      if Real.== (scale, 0.0) then {c = 1.0, s = 0.0, r = 0.0, z = 0.0}
      else
        let
          val sa = a / scale
          val sb = b / scale
          val r = Real.copySign (scale * Math.sqrt (sa * sa + sb * sb), roe)
          val c = a / r
          val s = b / r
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
        | _ => (ca, ra, tr, NoTrans)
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
      val (n, trA, trB) = case tr of NoTrans => (ra, NoTrans, Trans) | _ => (ca, tr, NoTrans)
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
              val aArr = RealVector.tabulate (m * m, fn idx =>
                let val i = idx div m val j = idx mod m
                    val raw = case I.store a of D.SReal64 v => RealVector.sub (v, I.offset a + (if isTr then j * (hd (I.strides a)) + i * (List.nth (I.strides a, 1)) else i * (hd (I.strides a)) + j * (List.nth (I.strides a, 1)))) | _ => 0.0
                in raw end)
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
      val _ = getFieldOps ("trsm", dt)
      val (ra, ca) = checkRank2 ("trsm", "a", a)
      val (rb, cb) = checkRank2 ("trsm", "b", b)
      val () =
        if ra <> ca then TensorError.fail (TensorError.ShapeMismatch, "trsm: matrix a must be square")
        else
          case sd of
            Left => if ra <> rb then TensorError.fail (TensorError.ShapeMismatch, "trsm Left: a and b row mismatch") else ()
          | Right => if ra <> cb then TensorError.fail (TensorError.ShapeMismatch, "trsm Right: a and b col mismatch") else ()
    in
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
end
