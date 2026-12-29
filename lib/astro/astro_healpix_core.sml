(* Internal pure-SML NESTED HEALPix pixelization and spherical region queries
   for `AstroMoc` and `AstroSolve` in `lib/astro` core (zero `fft` / `Fits` deps). *)
structure AstroHealpixCore =
struct
  type pix = Word64.word
  type uniq = Word64.word

  val maxOrder : int = 29
  val pi = AstroConst.pi
  val twoPi = AstroConst.twoPi
  val halfPi = 0.5 * pi
  val twoOverThree = 2.0 / 3.0
  val invHalfPi = 2.0 / pi

  fun fail (code, ctx, msg) =
    raise AstroError.Error {
      code = code,
      context = ctx,
      message = msg
    }

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun outOfRange (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)

  val maxNside64 : Int64.int = Int64.fromLarge (Word64.toLargeInt (Word64.<< (0w1, 0w29)))
  val mask32 : Word64.word = 0wx00000000FFFFFFFF
  val mask16 : Word64.word = 0wx0000FFFF0000FFFF
  val mask08 : Word64.word = 0wx00FF00FF00FF00FF
  val mask04 : Word64.word = 0wx0F0F0F0F0F0F0F0F
  val mask02 : Word64.word = 0wx3333333333333333
  val mask01 : Word64.word = 0wx5555555555555555

  fun isPowerOfTwo64 (n : Int64.int) : bool =
    if n <= 0 then false
    else
      let val w = Word64.fromLargeInt (Int64.toLarge n)
      in Word64.andb (w, Word64.- (w, 0w1)) = 0w0 end

  fun nsideToOrder (nside : Int64.int) : int option =
    if nside < 1 orelse nside > maxNside64 orelse not (isPowerOfTwo64 nside) then NONE
    else
      let
        fun loop (p : Int64.int, k : int) =
          if p = nside then SOME k
          else loop (Int64.* (p, 2), k + 1)
      in
        loop (1, 0)
      end

  fun validateOrder (ctx : string, order : int) : int =
    if order < 0 orelse order > maxOrder then
      outOfRange (ctx, "HEALPix order must be in [0, 29]")
    else order

  fun validateNside (ctx : string, nside : Int64.int) : int * Int64.int =
    if nside <= 0 then
      invalidArg (ctx, "nside must be positive")
    else if nside > maxNside64 then
      outOfRange (ctx, "nside exceeds 2^29")
    else
      case nsideToOrder nside of
        SOME ord => (ord, nside)
      | NONE => invalidArg (ctx, "nside must be a power of two")

  fun orderToNside (order : int) : Int64.int =
    let val k = validateOrder ("Healpix.orderToNside", order)
    in Int64.fromLarge (Word64.toLargeInt (Word64.<< (0w1, Word.fromInt k))) end

  fun npixFast (nside : Int64.int) : Word64.word =
    let val w = Word64.fromLargeInt (Int64.toLarge nside)
    in Word64.* (0w12, Word64.* (w, w)) end

  fun nsideToNpix (nside : Int64.int) : Word64.word =
    let
      val (_, ns) = validateNside ("Healpix.nsideToNpix", nside)
    in
      npixFast ns
    end

  fun nsideToPixAreaSr (nside : Int64.int) : real =
    (4.0 * pi) / Real.fromLargeInt (Word64.toLargeInt (nsideToNpix nside))

  fun nsideToResolutionRad (nside : Int64.int) : real =
    Math.sqrt (nsideToPixAreaSr nside)

  fun validatePix (ctx : string, nside : Int64.int, p : pix) : Word64.word =
    if Word64.>= (p, npixFast nside) then
      outOfRange (ctx, "pixel index out of bounds [0, 12*nside^2)")
    else p

  fun isqrt64 (x : Word64.word) : Word64.word =
    if x = 0w0 then 0w0
    else
      let
        val approx =
          Word64.fromLargeInt (Real.toLargeInt IEEEReal.TO_ZERO
            (Math.sqrt (Real.fromLargeInt (Word64.toLargeInt x))))
        val g0 = if approx = 0w0 then 0w1 else approx
        fun refine g =
          let
            val q = Word64.div (x, g)
            val g' = Word64.>> (Word64.+ (g, q), 0w1)
          in
            if Word64.< (g', g) then refine g'
            else
              let
                fun stepUp s =
                  let val s1 = Word64.+ (s, 0w1)
                  in if Word64.<= (s1, Word64.div (x, s1)) then stepUp s1 else s end
                fun stepDown s =
                  if Word64.> (s, Word64.div (x, s)) then stepDown (Word64.- (s, 0w1))
                  else s
              in
                if Word64.> (g, q) then stepDown g else stepUp g
              end
          end
      in
        refine g0
      end

  fun spreadBits (x : Word64.word) : Word64.word =
    let
      val x0 = Word64.andb (x, mask32)
      val x1 = Word64.andb (Word64.orb (x0, Word64.<< (x0, 0w16)), mask16)
      val x2 = Word64.andb (Word64.orb (x1, Word64.<< (x1, 0w8)), mask08)
      val x3 = Word64.andb (Word64.orb (x2, Word64.<< (x2, 0w4)), mask04)
      val x4 = Word64.andb (Word64.orb (x3, Word64.<< (x3, 0w2)), mask02)
    in
      Word64.andb (Word64.orb (x4, Word64.<< (x4, 0w1)), mask01)
    end

  fun compressBits (v : Word64.word) : Word64.word =
    let
      val x0 = Word64.andb (v, mask01)
      val x1 = Word64.andb (Word64.orb (x0, Word64.>> (x0, 0w1)), mask02)
      val x2 = Word64.andb (Word64.orb (x1, Word64.>> (x1, 0w2)), mask04)
      val x3 = Word64.andb (Word64.orb (x2, Word64.>> (x2, 0w4)), mask08)
      val x4 = Word64.andb (Word64.orb (x3, Word64.>> (x3, 0w8)), mask16)
    in
      Word64.andb (Word64.orb (x4, Word64.>> (x4, 0w16)), mask32)
    end

  val jrll : Int64.int vector = Vector.fromList [2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4]
  val jpll : Int64.int vector = Vector.fromList [1, 3, 5, 7, 0, 2, 4, 6, 1, 3, 5, 7]

  fun xyf2nest (order : int, ix : Int64.int, iy : Int64.int, face : int) : pix =
    let
      val wx = spreadBits (Word64.fromLargeInt (Int64.toLarge ix))
      val wy = spreadBits (Word64.fromLargeInt (Int64.toLarge iy))
      val wf = Word64.fromInt face
      val shift = Word.fromInt (2 * order)
    in
      Word64.+ (Word64.<< (wf, shift), Word64.orb (wx, Word64.<< (wy, 0w1)))
    end

  fun nest2xyf (order : int, p : pix) : Int64.int * Int64.int * int =
    let
      val shift = Word.fromInt (2 * order)
      val face = Word64.toInt (Word64.>> (p, shift))
      val mask = Word64.- (Word64.<< (0w1, shift), 0w1)
      val rem = Word64.andb (p, mask)
      val ix = Int64.fromLarge (Word64.toLargeInt (compressBits rem))
      val iy = Int64.fromLarge (Word64.toLargeInt (compressBits (Word64.>> (rem, 0w1))))
    in
      (ix, iy, face)
    end

  fun xyf2ring (nside : Int64.int, ix : Int64.int, iy : Int64.int, face : int) : pix =
    let
      val nl4 = Int64.* (4, nside)
      val jr = Int64.- (Int64.- (Int64.* (Vector.sub (jrll, face), nside), ix), iy + 1)
      val (nr, kshift, nBefore) =
        if jr < nside then
          (jr, 0 : Int64.int, Int64.* (2, Int64.* (jr, jr - 1)))
        else if jr > Int64.* (3, nside) then
          let
            val nr0 = Int64.- (nl4, jr)
            val np = Int64.fromLarge (Word64.toLargeInt (npixFast nside))
          in
            (nr0, 0, Int64.- (np, Int64.* (2, Int64.* (nr0 + 1, nr0))))
          end
        else
          let
            val ncap = Int64.* (2, Int64.* (nside, nside - 1))
            val ks = Int64.mod (jr - nside, 2)
          in
            (nside, ks, Int64.+ (ncap, Int64.* (jr - nside, nl4)))
          end
      val jpRaw = Int64.div (Int64.+ (Int64.* (Vector.sub (jpll, face), nr), Int64.+ (ix - iy, 1 + kshift)), 2)
      val jp =
        if jpRaw > nl4 then Int64.- (jpRaw, nl4)
        else if jpRaw < 1 then Int64.+ (jpRaw, nl4)
        else jpRaw
      val ringIdx = Int64.+ (nBefore, jp - 1)
    in
      Word64.fromLargeInt (Int64.toLarge ringIdx)
    end

  fun ring2xyf (nside : Int64.int, p : pix) : Int64.int * Int64.int * int =
    let
      val nsW = Word64.fromLargeInt (Int64.toLarge nside)
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val ncapW = Word64.* (0w2, Word64.* (nsW, Word64.- (nsW, 0w1)))
      val npixW = npixFast nside
      val (iring, iphi, kshift, nr, face) =
        if Word64.< (p, ncapW) then
          let
            val irW = Word64.>> (Word64.+ (isqrt64 (Word64.+ (Word64.<< (p, 0w1), 0w1)), 0w1), 0w1)
            val iphiW = Word64.- (Word64.+ (p, 0w1), Word64.* (0w2, Word64.* (irW, Word64.- (irW, 0w1))))
            val ir = Int64.fromLarge (Word64.toLargeInt irW)
            val ip = Int64.fromLarge (Word64.toLargeInt iphiW)
            val f = Int64.toInt (Int64.div (ip - 1, ir))
          in
            (ir, ip, 0 : Int64.int, ir, f)
          end
        else if Word64.< (p, Word64.- (npixW, ncapW)) then
          let
            val ip = Int64.fromLarge (Word64.toLargeInt (Word64.- (p, ncapW)))
            val ir = Int64.+ (Int64.div (ip, nl4), nside)
            val iph = Int64.+ (Int64.mod (ip, nl4), 1)
            val ks = Int64.mod (ir + nside, 2)
            val ire = ir - nside + 1
            val irm = nl2 + 2 - ire
            val ifm = Int64.toInt (Int64.div (iph - Int64.div (ire, 2) + nside - 1, nside))
            val ifp = Int64.toInt (Int64.div (iph - Int64.div (irm, 2) + nside - 1, nside))
            val f =
              if ifp = ifm then (ifp mod 4) + 4
              else if ifp < ifm then ifp
              else ifm + 8
          in
            (ir, iph, ks, nside, f)
          end
        else
          let
            val ipW = Word64.- (npixW, p)
            val irsW = Word64.>> (Word64.+ (isqrt64 (Word64.- (Word64.<< (ipW, 0w1), 0w1)), 0w1), 0w1)
            val iphiW = Word64.- (Word64.+ (Word64.<< (irsW, 0w2), 0w1),
                          Word64.- (ipW, Word64.* (0w2, Word64.* (irsW, Word64.- (irsW, 0w1)))))
            val irs = Int64.fromLarge (Word64.toLargeInt irsW)
            val ip = Int64.fromLarge (Word64.toLargeInt iphiW)
            val ir = Int64.- (nl4, irs)
            val f = 8 + Int64.toInt (Int64.div (ip - 1, irs))
          in
            (ir, ip, 0, irs, f)
          end
      val irt = Int64.+ (Int64.- (iring, Int64.* (Vector.sub (jrll, face), nside)), 1)
      val iptRaw = Int64.- (Int64.- (Int64.* (2, iphi), Int64.* (Vector.sub (jpll, face), nr)), kshift + 1)
      val ipt = if iptRaw >= nl2 then Int64.- (iptRaw, Int64.* (8, nside)) else iptRaw
      val ix = Int64.div (Int64.- (ipt, irt), 2)
      val iy = Int64.div (Int64.~ (Int64.+ (ipt, irt)), 2)
    in
      (ix, iy, face)
    end

  fun toUniq (order : int, nestPix : pix) : uniq =
    let
      val k = validateOrder ("Healpix.toUniq", order)
      val np = npixFast (orderToNside k)
      val () =
        if Word64.>= (nestPix, np) then
          outOfRange ("Healpix.toUniq", "pixel index out of bounds for order")
        else ()
      val base = Word64.<< (0w4, Word.fromInt (2 * k))
    in
      Word64.+ (base, nestPix)
    end

  fun fromUniq (u : uniq) : int * pix =
    if Word64.< (u, 0w4) then
      invalidArg ("Healpix.fromUniq", "UNIQ value must be >= 4")
    else
      let
        fun findOrder (k, base : Word64.word) =
          if k > maxOrder then
            outOfRange ("Healpix.fromUniq", "UNIQ value exceeds order 29")
          else
            let val nextBase = Word64.<< (base, 0w2)
            in
              if Word64.< (u, nextBase) then (k, Word64.- (u, base))
              else findOrder (k + 1, nextBase)
            end
      in
        findOrder (0, 0w4)
      end

  fun wrap2PiReal (x : real) : real =
    let
      val r0 = Real.rem (x, twoPi)
      val r1 = if r0 < 0.0 then r0 + twoPi else r0
    in
      if r1 >= twoPi orelse Real.== (r1, 0.0) then 0.0 else r1
    end

  fun floor64 (x : real) : Int64.int =
    Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF x)

  fun clamp64 (lo : Int64.int, hi : Int64.int, x : Int64.int) : Int64.int =
    if x < lo then lo else if x > hi then hi else x

  fun loc2xyf (nside : Int64.int, z : real, phi : real, sthOpt : real option) : Int64.int * Int64.int * int =
    let
      val za = Real.abs z
      val tt0 = wrap2PiReal phi * invHalfPi
      val tt1 = if tt0 >= 4.0 orelse Real.== (tt0, 0.0) then 0.0 else tt0
      val tt = if 0.5 + tt1 >= 4.5 then 0.0 else tt1
      val nsReal = Real.fromLargeInt (Int64.toLarge nside)
    in
      if za <= twoOverThree then
        let
          val temp1 = nsReal * (0.5 + tt)
          val temp2 = nsReal * z * 0.75
          val jp = Int64.max (0, floor64 (temp1 - temp2))
          val jm = Int64.max (0, floor64 (temp1 + temp2))
          val ifp = Int64.div (jp, nside)
          val ifm = Int64.div (jm, nside)
          val face =
            if ifp = ifm then Int64.toInt (Int64.mod (ifp, 4)) + 4
            else if ifp < ifm then Int64.toInt (Int64.mod (ifp, 4))
            else Int64.toInt (Int64.mod (ifm, 4)) + 8
          val ix = Int64.mod (jm, nside)
          val iy = Int64.- (nside - 1, Int64.mod (jp, nside))
        in
          (ix, iy, face)
        end
      else
        let
          val nttRaw = Real.floor tt
          val ntt = if nttRaw >= 4 then 3 else if nttRaw < 0 then 0 else nttRaw
          val tp = tt - Real.fromInt ntt
          val tmp =
            case sthOpt of
              SOME sth => nsReal * sth / Math.sqrt ((1.0 + za) / 3.0)
            | NONE => nsReal * Math.sqrt (Real.max (0.0, 3.0 * (1.0 - za)))
          val jp0 = floor64 (tp * tmp)
          val jm0 = floor64 ((1.0 - tp) * tmp)
          val jp = clamp64 (0, nside - 1, jp0)
          val jm = clamp64 (0, nside - 1, jm0)
        in
          if z >= 0.0 then (nside - 1 - jm, nside - 1 - jp, ntt)
          else (jp, jm, ntt + 8)
        end
    end

  fun pix2locNest (nside : Int64.int, order : int, p : pix)
      : {z : real, phi : real, sth : real} =
    let
      val (ix, iy, face) = nest2xyf (order, p)
      val ringPix = xyf2ring (nside, ix, iy, face)
      val nsW = Word64.fromLargeInt (Int64.toLarge nside)
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val ncapW = Word64.* (0w2, Word64.* (nsW, Word64.- (nsW, 0w1)))
      val npixW = npixFast nside
      val npixR = Real.fromLargeInt (Word64.toLargeInt npixW)
      val fact2 = 4.0 / npixR
      val fact1 = Real.fromLargeInt (Int64.toLarge nl2) * fact2
    in
      if Word64.< (ringPix, ncapW) then
        let
          val irW = Word64.>> (Word64.+ (isqrt64 (Word64.+ (Word64.<< (ringPix, 0w1), 0w1)), 0w1), 0w1)
          val iphiW = Word64.- (Word64.+ (ringPix, 0w1), Word64.* (0w2, Word64.* (irW, Word64.- (irW, 0w1))))
          val irR = Real.fromLargeInt (Word64.toLargeInt irW)
          val ipR = Real.fromLargeInt (Word64.toLargeInt iphiW)
          val ir2f = irR * irR * fact2
          val z = 1.0 - ir2f
          val sth = Math.sqrt (Real.max (0.0, ir2f * (2.0 - ir2f)))
          val phi = (ipR - 0.5) * halfPi / irR
        in
          {z = z, phi = phi, sth = sth}
        end
      else if Word64.< (ringPix, Word64.- (npixW, ncapW)) then
        let
          val ip = Int64.fromLarge (Word64.toLargeInt (Word64.- (ringPix, ncapW)))
          val iring = Int64.+ (Int64.div (ip, nl4), nside)
          val iphi = Int64.+ (Int64.mod (ip, nl4), 1)
          val fodd = if Int64.mod (iring + nside, 2) = 1 then 1.0 else 0.5
          val z = Real.fromLargeInt (Int64.toLarge (nl2 - iring)) * fact1
          val sth = Math.sqrt (Real.max (0.0, (1.0 - z) * (1.0 + z)))
          val phi = (Real.fromLargeInt (Int64.toLarge iphi) - fodd) * pi / Real.fromLargeInt (Int64.toLarge nl2)
        in
          {z = z, phi = phi, sth = sth}
        end
      else
        let
          val ipW = Word64.- (npixW, ringPix)
          val irsW = Word64.>> (Word64.+ (isqrt64 (Word64.- (Word64.<< (ipW, 0w1), 0w1)), 0w1), 0w1)
          val iphiW = Word64.- (Word64.+ (Word64.<< (irsW, 0w2), 0w1),
                        Word64.- (ipW, Word64.* (0w2, Word64.* (irsW, Word64.- (irsW, 0w1)))))
          val irR = Real.fromLargeInt (Word64.toLargeInt irsW)
          val ipR = Real.fromLargeInt (Word64.toLargeInt iphiW)
          val ir2f = irR * irR * fact2
          val z = ir2f - 1.0
          val sth = Math.sqrt (Real.max (0.0, ir2f * (2.0 - ir2f)))
          val phi = (ipR - 0.5) * halfPi / irR
        in
          {z = z, phi = phi, sth = sth}
        end
    end

  fun lonLat2pixNest (nside : Int64.int) {lon : AstroConst.angle, lat : AstroConst.angle} : pix =
    let
      val ctx = "Healpix.lonLat2pix"
      val (order, ns) = validateNside (ctx, nside)
      val phi = AstroConst.toRad lon
      val latRaw = AstroConst.toRad lat
      val _ = if latRaw < ~halfPi - 1.0e~12 orelse latRaw > halfPi + 1.0e~12 then
                outOfRange (ctx, "latitude out of [-pi/2, pi/2]")
              else ()
      val latR = if latRaw < ~halfPi then ~halfPi else if latRaw > halfPi then halfPi else latRaw
      val z = Math.sin latR
      val sthOpt = if Real.abs latR > halfPi - 0.05 then SOME (Real.max (0.0, Math.cos latR)) else NONE
      val (ix, iy, face) = loc2xyf (ns, z, phi, sthOpt)
    in
      xyf2nest (order, ix, iy, face)
    end

  fun vec2pixNest (nside : Int64.int) (v : AstroConst.vec3) : pix =
    let
      val ctx = "Healpix.vec2pix"
      val (order, ns) = validateNside (ctx, nside)
      val (u, _) = AstroConst.vecUnit v
      val z = #z u
      val phi = Math.atan2 (#y u, #x u)
      val sthOpt =
        if Real.abs z > 0.99 then SOME (Math.sqrt (#x u * #x u + #y u * #y u))
        else NONE
      val (ix, iy, face) = loc2xyf (ns, z, phi, sthOpt)
    in
      xyf2nest (order, ix, iy, face)
    end

  fun pix2vecNest (nside : Int64.int) (p : pix) : AstroConst.vec3 =
    let
      val ctx = "Healpix.pix2vec"
      val (order, ns) = validateNside (ctx, nside)
      val _ = validatePix (ctx, ns, p)
      val {z, phi, sth} = pix2locNest (ns, order, p)
    in
      {x = sth * Math.cos phi, y = sth * Math.sin phi, z = z}
    end

  fun uvf2vec (u : real, v : real, face : int) : AstroConst.vec3 =
    let
      val jr = Real.fromLargeInt (Int64.toLarge (Vector.sub (jrll, face))) - u - v
      val jpllR = Real.fromLargeInt (Int64.toLarge (Vector.sub (jpll, face)))
      val (z, phi, sth) =
        if jr < 1.0 then
          if jr <= 1.0e~15 then (1.0, 0.0, 0.0)
          else
            let
              val tmp = jr * jr / 3.0
              val z0 = 1.0 - tmp
              val s0 = Math.sqrt (Real.max (0.0, tmp * (2.0 - tmp)))
              val phi0 = (jpllR * jr + u - v) * (0.25 * pi) / jr
            in
              (z0, phi0, s0)
            end
        else if jr > 3.0 then
          let val nr = 4.0 - jr
          in
            if nr <= 1.0e~15 then (~1.0, 0.0, 0.0)
            else
              let
                val tmp = nr * nr / 3.0
                val z0 = tmp - 1.0
                val s0 = Math.sqrt (Real.max (0.0, tmp * (2.0 - tmp)))
                val phi0 = (jpllR * nr + u - v) * (0.25 * pi) / nr
              in
                (z0, phi0, s0)
              end
          end
        else
          let
            val z0 = (2.0 - jr) * twoOverThree
            val s0 = Math.sqrt (Real.max (0.0, (1.0 - z0) * (1.0 + z0)))
            val phi0 = (jpllR + u - v) * (0.25 * pi)
          in
            (z0, phi0, s0)
          end
    in
      {x = sth * Math.cos phi, y = sth * Math.sin phi, z = z}
    end

  fun cornersNest (nside : Int64.int, order : int, p : pix) : AstroConst.vec3 vector =
    let
      val (ix, iy, face) = nest2xyf (order, p)
      val invNs = 1.0 / Real.fromLargeInt (Int64.toLarge nside)
      val x0 = Real.fromLargeInt (Int64.toLarge ix)
      val y0 = Real.fromLargeInt (Int64.toLarge iy)
    in
      Vector.fromList [
        uvf2vec ((x0 + 1.0) * invNs, (y0 + 1.0) * invNs, face),
        uvf2vec (x0 * invNs,         (y0 + 1.0) * invNs, face),
        uvf2vec (x0 * invNs,         y0 * invNs,         face),
        uvf2vec ((x0 + 1.0) * invNs, y0 * invNs,         face)
      ]
    end

  fun ringZ (nside : Int64.int, iring : Int64.int) : real =
    let
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val npixR = Real.fromLargeInt (Word64.toLargeInt (npixFast nside))
      val fact2 = 4.0 / npixR
      val fact1 = Real.fromLargeInt (Int64.toLarge nl2) * fact2
    in
      if iring < nside then
        let val r = Real.fromLargeInt (Int64.toLarge iring) in 1.0 - r * r * fact2 end
      else if iring <= Int64.* (3, nside) then
        Real.fromLargeInt (Int64.toLarge (nl2 - iring)) * fact1
      else
        let val r = Real.fromLargeInt (Int64.toLarge (nl4 - iring)) in r * r * fact2 - 1.0 end
    end

  fun ringInfo (nside : Int64.int, iring : Int64.int)
      : {startPix : Word64.word, ringPix : Int64.int, shifted : bool, z : real} =
    let
      val nl4 = Int64.* (4, nside)
      val ncap = Int64.* (2, Int64.* (nside, nside - 1))
      val npix = Int64.fromLarge (Word64.toLargeInt (npixFast nside))
      val z = ringZ (nside, iring)
    in
      if iring < nside then
        let val sp = Int64.* (2, Int64.* (iring, iring - 1))
        in {startPix = Word64.fromLargeInt (Int64.toLarge sp),
            ringPix = Int64.* (4, iring), shifted = true, z = z}
        end
      else if iring <= Int64.* (3, nside) then
        let
          val sp = Int64.+ (ncap, Int64.* (iring - nside, nl4))
          val sh = Int64.mod (iring - nside, 2) = 0
        in
          {startPix = Word64.fromLargeInt (Int64.toLarge sp),
           ringPix = nl4, shifted = sh, z = z}
        end
      else
        let
          val nr = Int64.- (nl4, iring)
          val sp = Int64.- (npix, Int64.* (2, Int64.* (nr + 1, nr)))
        in
          {startPix = Word64.fromLargeInt (Int64.toLarge sp),
           ringPix = Int64.* (4, nr), shifted = true, z = z}
        end
    end

  fun ringAbove (nside : Int64.int, z : real) : Int64.int =
    let
      val az = Real.abs z
      val nsR = Real.fromLargeInt (Int64.toLarge nside)
    in
      if az > twoOverThree then
        let val ir = floor64 (nsR * Math.sqrt (3.0 * (1.0 - az)))
        in if z > 0.0 then ir else Int64.* (4, nside) - ir - 1 end
      else
        floor64 (nsR * (2.0 - 1.5 * z))
    end

  fun angDistUnit (u : AstroConst.vec3, v : AstroConst.vec3) : real =
    let
      val dx = #x u - #x v
      val dy = #y u - #y v
      val dz = #z u - #z v
      val d2 = dx * dx + dy * dy + dz * dz
      val halfChord = 0.5 * Math.sqrt (Real.max (0.0, d2))
    in
      2.0 * Math.asin (Real.min (1.0, halfChord))
    end

  fun distToArc (q : AstroConst.vec3, a : AstroConst.vec3, b : AstroConst.vec3) : real =
    let
      val nRaw = AstroConst.vecCross (a, b)
      val nn = AstroConst.vecNorm nRaw
    in
      if nn <= 1.0e~15 then angDistUnit (q, a)
      else
        let
          val n = AstroConst.vecScale (1.0 / nn, nRaw)
          val t1 = AstroConst.vecDot (q, AstroConst.vecCross (n, a))
          val t2 = AstroConst.vecDot (q, AstroConst.vecCross (b, n))
        in
          if t1 >= 0.0 andalso t2 >= 0.0 then
            Math.asin (Real.min (1.0, Real.abs (AstroConst.vecDot (q, n))))
          else
            Real.min (angDistUnit (q, a), angDistUnit (q, b))
        end
    end

  fun pixOverlapsDiscNest (nside : Int64.int, order : int, center : AstroConst.vec3, radiusRad : real, p : pix) : bool =
    if angDistUnit (center, pix2vecNest nside p) <= radiusRad then true
    else if vec2pixNest nside center = p then true
    else
      let
        val corners = cornersNest (nside, order, p)
        val c0 = Vector.sub (corners, 0)
        val c1 = Vector.sub (corners, 1)
        val c2 = Vector.sub (corners, 2)
        val c3 = Vector.sub (corners, 3)
      in
        distToArc (center, c0, c1) <= radiusRad
        orelse distToArc (center, c1, c2) <= radiusRad
        orelse distToArc (center, c2, c3) <= radiusRad
        orelse distToArc (center, c3, c0) <= radiusRad
      end

  fun queryDiscNest (nside : Int64.int)
      {center : AstroConst.vec3, radiusRad : real, inclusive : bool} : pix vector =
    let
      val ctx = "Healpix.queryDisc"
      val (order, ns) = validateNside (ctx, nside)
      val () =
        if not (Real.isFinite radiusRad) orelse radiusRad < 0.0 then
          invalidArg (ctx, "radiusRad must be finite and >= 0")
        else ()
      val (u, _) = AstroConst.vecUnit center
      val maxPixRad = 1.65 * nsideToResolutionRad ns
      val effRad = Real.min (pi, if inclusive then radiusRad + maxPixRad else radiusRad)
    in
      if radiusRad >= pi then
        let
          val np = npixFast ns
          val () =
            if Word64.> (np, Word64.fromInt Vector.maxLen) then
              fail (AstroError.LimitExceeded, ctx, "full-sky query exceeds Vector.maxLen")
            else ()
        in
          Vector.tabulate (Word64.toInt np, Word64.fromInt)
        end
      else
        let
          val thetaC = Math.atan2 (Math.sqrt (#x u * #x u + #y u * #y u), #z u)
          val phiC = wrap2PiReal (Math.atan2 (#y u, #x u))
          val thLo = Real.max (0.0, thetaC - effRad)
          val thHi = Real.min (pi, thetaC + effRad)
          val nl4 = Int64.* (4, ns)
          val irMin = Int64.max (1, ringAbove (ns, Math.cos thLo))
          val irMax = Int64.min (nl4 - 1, ringAbove (ns, Math.cos thHi) + 1)
          val z0 = #z u
          val sinTheta0 = Math.sqrt (#x u * #x u + #y u * #y u)
          val cosEff = Math.cos effRad

          fun scanRing (ir, acc) =
            if ir > irMax then acc
            else
              let
                val info = ringInfo (ns, ir)
                val zr = #z info
                val sthr = Math.sqrt (Real.max (0.0, (1.0 - zr) * (1.0 + zr)))
                val nr = #ringPix info
                val nrR = Real.fromLargeInt (Int64.toLarge nr)
                val sp = #startPix info
                val shift = if #shifted info then 0.5 else 0.0
                val dphiOpt =
                  if sthr <= 1.0e~15 orelse sinTheta0 <= 1.0e~15 then
                    if z0 * zr + sinTheta0 * sthr >= cosEff then SOME pi else NONE
                  else
                    let val cosDphi = (cosEff - z0 * zr) / (sinTheta0 * sthr)
                    in
                      if cosDphi <= ~1.0 then SOME pi
                      else if cosDphi >= 1.0 then
                        if z0 * zr + sinTheta0 * sthr >= cosEff then SOME 0.0 else NONE
                      else SOME (Math.acos cosDphi)
                    end
              in
                case dphiOpt of
                  NONE => scanRing (ir + 1, acc)
                | SOME dphi =>
                    let
                      val (jLo, jHi) =
                        if dphi >= pi - 1.0e~12 then (0 : Int64.int, nr - 1)
                        else
                          let
                            val phi1 = phiC - dphi
                            val phi2 = phiC + dphi
                            val a = floor64 (phi1 * nrR / twoPi - shift)
                            val b = floor64 (phi2 * nrR / twoPi - shift) + 1
                          in
                            if b - a + 1 >= nr then (0, nr - 1) else (a, b)
                          end
                      fun collect (j, lst) =
                        if j > jHi then lst
                        else
                          let
                            val idx = Int64.mod (j, nr)
                            val rp = Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge idx))
                            val (ix, iy, f) = ring2xyf (ns, rp)
                            val p = xyf2nest (order, ix, iy, f)
                            val keep =
                              if inclusive then pixOverlapsDiscNest (ns, order, u, radiusRad, p)
                              else angDistUnit (u, pix2vecNest ns p) <= radiusRad
                          in
                            collect (j + 1, if keep then p :: lst else lst)
                          end
                    in
                      scanRing (ir + 1, collect (jLo, acc))
                    end
              end
          val raw = Vector.fromList (List.rev (scanRing (irMin, [])))
        in
          VectorSort.sortUnique Word64.compare raw
        end
    end

  fun segmentsIntersectSph (a : AstroConst.vec3, b : AstroConst.vec3,
                            c : AstroConst.vec3, d : AstroConst.vec3) : bool =
    let
      val n1 = AstroConst.vecCross (a, b)
      val n2 = AstroConst.vecCross (c, d)
      val line = AstroConst.vecCross (n1, n2)
      val ln = AstroConst.vecNorm line
    in
      if ln <= 1.0e~15 then false
      else
        let
          val p = AstroConst.vecScale (1.0 / ln, line)
          fun onArc (u, v, pt) =
            let val nn = AstroConst.vecCross (u, v)
            in
              AstroConst.vecDot (pt, AstroConst.vecCross (nn, u)) >= ~1.0e~12
              andalso AstroConst.vecDot (pt, AstroConst.vecCross (v, nn)) >= ~1.0e~12
            end
        in
          (onArc (a, b, p) andalso onArc (c, d, p))
          orelse (onArc (a, b, AstroConst.vecScale (~1.0, p))
                  andalso onArc (c, d, AstroConst.vecScale (~1.0, p)))
        end
    end

  fun queryPolygonNest (nside : Int64.int)
      {vertices : AstroConst.vec3 vector, inclusive : bool} : pix vector =
    let
      val ctx = "Healpix.queryPolygon"
      val (order, ns) = validateNside (ctx, nside)
      val nv = Vector.length vertices
      val () = if nv < 3 then invalidArg (ctx, "polygon must have at least 3 vertices") else ()
      val verts = Vector.map (fn v => #1 (AstroConst.vecUnit v)) vertices
      val sumV = Vector.foldl (fn (v, acc) => AstroConst.vecAdd (v, acc)) (AstroConst.vec3 (0.0, 0.0, 0.0)) verts
      val (centroid, _) = AstroConst.vecUnit sumV
        handle AstroError.Error _ => invalidArg (ctx, "degenerate polygon vertices")
      val edges = Vector.tabulate (nv, fn i =>
        let
          val a = Vector.sub (verts, i)
          val b = Vector.sub (verts, (i + 1) mod nv)
          val n = AstroConst.vecCross (a, b)
          val nn = AstroConst.vecNorm n
          val () = if nn <= 1.0e~14 then invalidArg (ctx, "duplicate or antipodal polygon vertices") else ()
        in
          (a, b, AstroConst.vecScale (1.0 / nn, n))
        end)
      val sign =
        if AstroConst.vecDot (#3 (Vector.sub (edges, 0)), centroid) >= 0.0 then 1.0 else ~1.0
      val inwardEdges = Vector.map (fn (a, b, n) => (a, b, AstroConst.vecScale (sign, n))) edges
      fun pointInPoly (pt : AstroConst.vec3) : bool =
        Vector.all (fn (_, _, n) => AstroConst.vecDot (pt, n) >= ~1.0e~13) inwardEdges
      val boundRad = Vector.foldl (fn (v, mx) => Real.max (mx, angDistUnit (centroid, v))) 0.0 verts
      val candidates = queryDiscNest nside {center = centroid, radiusRad = boundRad, inclusive = inclusive}
      val vertPixs =
        if inclusive then Vector.map (fn v => vec2pixNest ns v) verts
        else Vector.fromList []
      fun overlapsPoly (p : pix) : bool =
        if pointInPoly (pix2vecNest ns p) then true
        else if Vector.exists (fn vp => vp = p) vertPixs then true
        else
          let val corners = cornersNest (ns, order, p)
          in
            if Vector.exists pointInPoly corners then true
            else
              let
                val c0 = Vector.sub (corners, 0)
                val c1 = Vector.sub (corners, 1)
                val c2 = Vector.sub (corners, 2)
                val c3 = Vector.sub (corners, 3)
              in
                Vector.exists (fn (va, vb, _) =>
                  segmentsIntersectSph (va, vb, c0, c1)
                  orelse segmentsIntersectSph (va, vb, c1, c2)
                  orelse segmentsIntersectSph (va, vb, c2, c3)
                  orelse segmentsIntersectSph (va, vb, c3, c0)) inwardEdges
              end
          end
      val acc = ref []
      val () =
        Vector.app (fn p =>
          if (if inclusive then overlapsPoly p else pointInPoly (pix2vecNest ns p)) then
            acc := p :: (!acc)
          else ()) candidates
    in
      VectorSort.sortUnique Word64.compare (Vector.fromList (List.rev (!acc)))
    end
end
