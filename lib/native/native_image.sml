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

  val version = 3
  val headerSize = 44

  fun hash (v : Word8Vector.vector) : int =
    let
      val h = Word8Vector.foldl (fn (b, h) => Word32.* (Word32.xorb (h, Word32.fromInt (Word8.toInt b)), 0wx01000193))
                                0wx811C9DC5 v
    in Word32.toInt (Word32.andb (h, 0wx3FFFFFFF)) end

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
      val b = ByteBuf.new (headerSize + Word8Vector.length code + 64 * List.length funcs + 256)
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
      fun need (at, n) = if at + n > len then raise Fail "native image: cut short" else ()
      (* every word of an image is below 2^30, which a 31-bit int holds *)
      fun w at =
        let val () = need (at, 4) val x = Binary.getU32LE (v, at)
        in if Word32.>= (x, 0wx40000000) then raise Fail "native image: a word past 2^30" else Word32.toInt x end
      fun str (at, n) = (need (at, n); CharVector.tabulate (n, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, at + i)))))
      val () = if len < headerSize orelse str (0, 4) <> "RNAT" orelse w 4 <> version
               then raise Fail "native image: not an image of this version" else ()
      val nfuncs = w 24 and ncode = w 28 and nhelp = w 32 and nreal = w 36
      fun list (0, at, _) = ([], at)
        | list (k, at, one) =
            let val (x, at') = one at
                val (xs, at'') = list (k - 1, at', one)
            in (x :: xs, at'') end
      val (helpers, at) = list (nhelp, headerSize, fn at => let val n = w (at + 4) in ((w at, str (at + 8, n)), at + 8 + n) end)
      val (reals, at) = list (nreal, at, fn at => ((w at, w (at + 4)), at + 8))
      val (funcs, at) =
        list (nfuncs, at, fn at =>
          let
            val length = setLength (w (at + 16))
            val (landings, at') =
              list (w (at + 24), at + 28, fn a => (need (a, 16); ((w a, w (a + 4), Binary.getU64LE (v, a + 8)), a + 16)))
            fun landing ((offset, pc, mask), set) = {offset = offset, pc = pc, mask = mask, set = set}
            fun set a =
              let
                val parts = Array.array (length, 0)
                fun word a =
                  let val k = w a
                  in
                    need (a, 12);
                    if 4 * k >= length then raise Fail "native image: a slot past the frame" else ();
                    List.app (fn i => Array.update (parts, 4 * k + i, Binary.getU16LE (v, a + 4 + 2 * i))) [0, 1, 2, 3];
                    ((), a + 12)
                  end
                val (_, a) = list (w a, a + 4, word)
              in (Array.vector parts, a) end
            val (landings, syncs, sets, at') =
              if length = 0 then (List.map (fn l => landing (l, 0)) landings, [], [], at')
              else
                let
                  val n = w (at' + 4)
                  val (sets, a) = list (n, at' + 8, set)
                  fun number a = let val k = w a in if k < n then k else raise Fail "native image: no such set" end
                  val (numbers, a) = list (List.length landings, a, fn a => (number a, a + 4))
                  val (syncs, a) = list (w at', a, fn a => ({pc = w a, set = number (a + 4)}, a + 8))
                in (ListPair.map landing (landings, numbers), syncs, sets, a) end
          in
            ({id = w at, start = w (at + 4), size = w (at + 8), regEntry = w (at + 12), frame = w (at + 16),
              need = w (at + 20), landings = landings, syncs = syncs, sets = sets}, at')
          end)
      val () = if len - at <> ncode then raise Fail "native image: its sizes do not add up" else ()
    in
      {layoutKey = w 8, programHash = w 12, programSize = w 16, nprog = w 20, funcs = funcs,
       code = Word8VectorSlice.vector (Word8VectorSlice.slice (v, at, NONE)), helpers = helpers, reals = reals,
       flags = w 40}
    end
end
