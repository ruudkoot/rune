(* An image of native code (NATIVE_IMAGE): written by the back end beside
   the program, read by runtime/register/jit/aot.c, whose layout this one
   follows word for word. *)
structure NativeImage :> NATIVE_IMAGE =
struct
  type set = int vector
  type landing = {offset : int, pc : int, mask : IntInf.int, set : int}
  type sync = {pc : int, set : int}
  type func = {id : int, start : int, size : int, regEntry : int, frame : int, need : int, landings : landing list,
               syncs : sync list, sets : set list}
  type image = {layoutKey : int, programHash : int, programSize : int, nprog : int, funcs : func list,
                code : Word8Vector.vector, helpers : (int * string) list, reals : (int * int) list, flags : int}

  val version = 4
  val headerSize = 44

  fun hash (v : Word8Vector.vector) : int =
    let
      val s = Byte.bytesToString v
      val n = String.size s
      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
      fun mix (h, w) =
        let val h = Word.andb (Word.* (Word.xorb (h, w), 0wx2C1B3C6D), 0wx3FFFFFFF)
        in Word.xorb (h, Word.>> (h, 0w15)) end
      fun go (i, h) =
        if n - i > 2
        then go (i + 3, mix (h, Word.orb (byte i, Word.orb (Word.<< (byte (i + 1), 0w8), Word.<< (byte (i + 2), 0w16)))))
        else if i < n then go (i + 1, mix (h, byte i))
        else h
    in Word.toInt (go (0, 0wx011C9DC5)) end

  fun u32 (b, n) = ByteBuf.pushU32LE (b, Word32.fromInt n)

  fun setLength frame = if frame > 64 then 4 * ((frame - 1) div 64) else 0
  (* a set is written as its words of 64 slots that are not 0, each with its
     number from 0: the top level may have a thousand slots, few of them live *)
  fun pushSet (b, set) =
    let
      fun part i = Vector.sub (set, i)
      fun empty k = part (4 * k) = 0 andalso part (4 * k + 1) = 0 andalso part (4 * k + 2) = 0 andalso part (4 * k + 3) = 0
      val words = Vector.length set div 4
      fun count k = if k = words then 0 else (if empty k then 0 else 1) + count (k + 1)
      fun push k =
        if k = words then ()
        else (if empty k then ()
              else (u32 (b, k); List.app (fn i => ByteBuf.pushU16LE (b, part (4 * k + i))) [0, 1, 2, 3]);
              push (k + 1))
    in u32 (b, count 0); push 0 end

  fun encode ({layoutKey, programHash, programSize, nprog, funcs, code, helpers, reals, flags} : image) =
    let
      val est = Word8Vector.length code
      val cap = if est > 1073741823 - headerSize - 256 then est else headerSize + est + 256
      val b = ByteBuf.new cap
    in
      ByteBuf.pushString (b, "RNAT");
      List.app (fn n => u32 (b, n))
               [version, layoutKey, programHash, programSize, nprog, List.length funcs, Word8Vector.length code,
                List.length helpers, List.length reals, flags];
      List.app (fn (off, name) => (u32 (b, off); u32 (b, String.size name); ByteBuf.pushString (b, name))) helpers;
      List.app (fn (off, ix) => (u32 (b, off); u32 (b, ix))) reals;
      List.app (fn {id, start, size, regEntry, frame, need, landings, syncs, sets} =>
                  (List.app (fn n => u32 (b, n)) [id, start, size, regEntry, frame, need, List.length landings];
                   List.app (fn {offset, pc, mask, ...} => (u32 (b, offset); u32 (b, pc); ByteBuf.pushU64LE (b, mask))) landings;
                   if setLength frame = 0 then ()
                   else
                     (u32 (b, List.length syncs); u32 (b, List.length sets);
                      List.app (fn set => pushSet (b, set)) sets;
                      List.app (fn {set, ...} : landing => u32 (b, set)) landings;
                      List.app (fn {pc, set} => (u32 (b, pc); u32 (b, set))) syncs)))
               funcs;
      ByteBuf.pushBytes (b, code);
      ByteBuf.toVector b
    end

  fun decode (v : Word8Vector.vector) : image =
    let
      val len = Word8Vector.length v
      fun need (at, n) = if at < 0 orelse n < 0 orelse n > len - at then raise Fail "native image: cut short" else ()
      (* every word of an image is below 2^30, which a 31-bit int holds *)
      fun w at =
        let val () = need (at, 4) val x = Binary.getU32LE (v, at)
        in if Word32.>= (x, 0wx40000000) then raise Fail "native image: a word past 2^30" else Word32.toInt x end
      fun str (at, n) = (need (at, n); CharVector.tabulate (n, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, at + i)))))
      val () = if len < headerSize orelse str (0, 4) <> "RNAT" orelse w 4 <> version
               then raise Fail "native image: not an image of this version" else ()
      val nfuncs = w 24 and ncode = w 28 and nhelp = w 32 and nreal = w 36
      fun list (k, at, minBytes, one) =
        if k < 0 orelse (minBytes > 0 andalso k > (len - at) div minBytes) then raise Fail "native image: cut short"
        else
          let
            fun go (0, at, acc) = (List.rev acc, at)
              | go (rem, at, acc) =
                  let val (x, at') = one at
                  in go (rem - 1, at', x :: acc) end
          in go (k, at, []) end
      val (helpers, at) = list (nhelp, headerSize, 8, fn at => let val n = w (at + 4) in ((w at, str (at + 8, n)), at + 8 + n) end)
      val (reals, at) = list (nreal, at, 8, fn at => ((w at, w (at + 4)), at + 8))
      val maxSetElems = Int.max (65536, if len > 268435455 then 1073741823 else 4 * len)
      val usedSetElems = ref 0
      val (funcs, at) =
        list (nfuncs, at, 28, fn at =>
          let
            val () = need (at, 28)
            val frame = w (at + 16)
            val () = if frame > 16777216 then raise Fail "native image: a frame too large" else ()
            val length = setLength frame
            val (landings, at') =
              list (w (at + 24), at + 28, 16, fn a => (need (a, 16); ((w a, w (a + 4), Binary.getU64LE (v, a + 8)), a + 16)))
            fun landing ((offset, pc, mask), set) = {offset = offset, pc = pc, mask = mask, set = set}
            fun set a =
              let
                val () = if length > maxSetElems - !usedSetElems then raise Fail "native image: too many frame sets" else ()
                val () = usedSetElems := !usedSetElems + length
                val parts = Array.array (length, 0)
                val nwords = length div 4
                fun word a =
                  let val () = need (a, 12) val k = w a
                  in
                    if k >= nwords then raise Fail "native image: a slot past the frame" else ();
                    List.app (fn i => Array.update (parts, 4 * k + i, Binary.getU16LE (v, a + 4 + 2 * i))) [0, 1, 2, 3];
                    ((), a + 12)
                  end
                val (_, a) = list (w a, a + 4, 12, word)
              in (Array.vector parts, a) end
            val (landings, syncs, sets, at') =
              if length = 0 then (List.map (fn l => landing (l, 0)) landings, [], [], at')
              else
                let
                  val () = need (at', 8)
                  val nsyncs = w at'
                  val n = w (at' + 4)
                  val (sets, a) = list (n, at' + 8, 4, set)
                  fun number a = let val k = w a in if k < n then k else raise Fail "native image: no such set" end
                  val (numbers, a) = list (List.length landings, a, 4, fn a => (number a, a + 4))
                  val (syncs, a) = list (nsyncs, a, 8, fn a => ({pc = w a, set = number (a + 4)}, a + 8))
                in (ListPair.map landing (landings, numbers), syncs, sets, a) end
          in
            ({id = w at, start = w (at + 4), size = w (at + 8), regEntry = w (at + 12), frame = frame,
              need = w (at + 20), landings = landings, syncs = syncs, sets = sets}, at')
          end)
      val () = if len - at <> ncode then raise Fail "native image: its sizes do not add up" else ()
    in
      {layoutKey = w 8, programHash = w 12, programSize = w 16, nprog = w 20, funcs = funcs,
       code = Word8VectorSlice.vector (Word8VectorSlice.slice (v, at, NONE)), helpers = helpers, reals = reals,
       flags = w 40}
    end
end
