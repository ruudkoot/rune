(* Shared unexported internals for `lib/nlp/tokenizers`:
   - O(n log n) versioned priority-queue BPE merge loop (`bpeMerge`)
   - Unigram Viterbi dynamic programming pass (`unigramViterbi`)
   - SentencePiece Darts-clone double-array charmap validator & lookup (`validatePrecompiled`, `precompiledPrefixSearch`)
   - `<0xXX>` byte-fallback helpers (`hexByteTok`, `parseByteFallbackToken`). *)
structure TokenizerUtil =
struct
  type precompiled_charmap = {
    units : Word32.word vector,
    pool : string
  }

  (* ---- Byte-fallback <0xXX> helpers ---- *)

  fun hexByteTok (b : int) : string =
    let
      fun hd n = if n < 10 then Char.chr (48 + n) else Char.chr (65 + (n - 10))
    in
      "<0x" ^ String.implode [hd (b div 16), hd (b mod 16)] ^ ">"
    end

  fun hexByteVal (c : char) : int option =
    let val o0 = Char.ord c
    in
      if o0 >= 48 andalso o0 <= 57 then SOME (o0 - 48)
      else if o0 >= 65 andalso o0 <= 70 then SOME (o0 - 55)
      else if o0 >= 97 andalso o0 <= 102 then SOME (o0 - 87)
      else NONE
    end

  fun parseByteFallbackToken (tok : string) : Word8.word option =
    if String.size tok = 6
       andalso String.isPrefix "<0x" tok
       andalso String.sub (tok, 5) = #">"
    then
      case (hexByteVal (String.sub (tok, 3)), hexByteVal (String.sub (tok, 4))) of
        (SOME hi, SOME lo) => SOME (Word8.fromInt (hi * 16 + lo))
      | _ => NONE
    else NONE

  (* ---- O(n log n) priority-queue BPE merge loop ---- *)

  fun bpeMerge {
        init : {sym : int, startByte : int, endByte : int} list,
        pairScore : {leftSym : int, rightSym : int, startByte : int, endByte : int} -> ('p * int) option,
        cmpScore : 'p * 'p -> order,
        dropout : {prob : real, seed : Word64.word} option
      } : {sym : int, startByte : int, endByte : int} list =
    let
      val numSyms = List.length init
    in
      if numSyms = 0 then []
      else if numSyms = 1 then init
      else
        let
          val symArr = Array.array (numSyms, ~1)
          val prevArr = Array.array (numSyms, ~1)
          val nextArr = Array.array (numSyms, ~1)
          val sbArr = Array.array (numSyms, 0)
          val ebArr = Array.array (numSyms, 0)
          val aliveArr = Array.array (numSyms, true)
          val verArr = Array.array (numSyms, 0)

          fun fill ([], _) = ()
            | fill ({sym, startByte, endByte} :: rest, i) =
                (Array.update (symArr, i, sym);
                 Array.update (prevArr, i, i - 1);
                 Array.update (nextArr, i, if i + 1 < numSyms then i + 1 else ~1);
                 Array.update (sbArr, i, startByte);
                 Array.update (ebArr, i, endByte);
                 fill (rest, i + 1))
          val () = fill (init, 0)

          type 'a cand = {
            score : 'a,
            pos : int,
            verL : int,
            verR : int
          }

          fun cmpCand (a : 'p cand, b : 'p cand) : order =
            case cmpScore (#score a, #score b) of
              EQUAL => Int.compare (#pos a, #pos b)
            | ord => ord

          val pq = PriorityQueue.new cmpCand

          fun pushPair i =
            if i < 0 then ()
            else
              let
                val j = Array.sub (nextArr, i)
              in
                if j < 0 then ()
                else
                  case pairScore {
                    leftSym = Array.sub (symArr, i),
                    rightSym = Array.sub (symArr, j),
                    startByte = Array.sub (sbArr, i),
                    endByte = Array.sub (ebArr, j)
                  } of
                    SOME (sc, _) =>
                      PriorityQueue.push (pq, {
                        score = sc,
                        pos = i,
                        verL = Array.sub (verArr, i),
                        verR = Array.sub (verArr, j)
                      })
                  | NONE => ()
              end

          fun initPairs i =
            if i >= numSyms - 1 then ()
            else (pushPair i; initPairs (i + 1))
          val () = initPairs 0

          fun isFresh (c : 'p cand) =
            let
              val i = #pos c
            in
              Array.sub (aliveArr, i)
              andalso Array.sub (verArr, i) = #verL c
              andalso let
                        val j = Array.sub (nextArr, i)
                      in
                        j >= 0
                        andalso Array.sub (aliveArr, j)
                        andalso Array.sub (verArr, j) = #verR c
                      end
            end

          val (dropProbOpt, initSeed) =
            case dropout of
              SOME {prob, seed} => (SOME prob, seed)
            | NONE => (NONE, 0w0)

          fun doMerge (i : int, rng : Random.gen, skipped : 'p cand list) =
            let
              val j = Array.sub (nextArr, i)
              val a = Array.sub (symArr, i)
              val b = Array.sub (symArr, j)
              val sb = Array.sub (sbArr, i)
              val eb = Array.sub (ebArr, j)
            in
              case pairScore {leftSym = a, rightSym = b, startByte = sb, endByte = eb} of
                NONE => loopMerge (rng, skipped)
              | SOME (_, mergedSym) =>
                  let
                    val k = Array.sub (nextArr, j)
                    val p = Array.sub (prevArr, i)
                  in
                    Array.update (symArr, i, mergedSym);
                    Array.update (ebArr, i, eb);
                    Array.update (verArr, i, Array.sub (verArr, i) + 1);
                    Array.update (aliveArr, j, false);
                    Array.update (verArr, j, Array.sub (verArr, j) + 1);
                    Array.update (nextArr, i, k);
                    if k >= 0 then Array.update (prevArr, k, i) else ();
                    List.app (fn sc =>
                      if isFresh sc then PriorityQueue.push (pq, sc) else ()) skipped;
                    pushPair p;
                    pushPair i;
                    loopMerge (rng, [])
                  end
            end

          and loopMerge (rng : Random.gen, skipped : 'p cand list) =
            case PriorityQueue.pop pq of
              NONE => ()
            | SOME c =>
                if not (isFresh c) then
                  loopMerge (rng, skipped)
                else
                  case dropProbOpt of
                    NONE => doMerge (#pos c, rng, skipped)
                  | SOME p =>
                      let
                        val (u, rng') = Random.real rng
                      in
                        if u < p then loopMerge (rng', c :: skipped)
                        else doMerge (#pos c, rng', skipped)
                      end

          val () = loopMerge (Random.fromSeed initSeed, [])

          fun collect (i, acc) =
            if i < 0 then List.rev acc
            else
              let
                val item = {
                  sym = Array.sub (symArr, i),
                  startByte = Array.sub (sbArr, i),
                  endByte = Array.sub (ebArr, i)
                }
              in
                collect (Array.sub (nextArr, i), item :: acc)
              end
        in
          collect (0, [])
        end
    end

  (* ---- Unigram Viterbi DP pass ---- *)

  fun unigramViterbi {
        trie : NlpTrie.DaTrie.t,
        edgeScore : int -> real option,
        unkScore : real,
        text : string,
        errMsg : string
      } : (int * int * int) list =
    let
      val n = String.size text
    in
      if n = 0 then []
      else
        let
          val bestScore = Array.array (n + 1, Real.negInf)
          val bestPrev = Array.array (n + 1, ~1)
          val bestTok = Array.array (n + 1, ~1)
          val safeUnkScore = if Real.isFinite unkScore then unkScore else ~20.0
          val () = Array.update (bestScore, 0, 0.0)

          fun dp pos =
            if pos >= n then ()
            else
              let
                val (_, charW) = Utf8.next (text, pos)
                val scPos = Array.sub (bestScore, pos)
              in
                if Real.isFinite scPos then
                  let
                    val matches = NlpTrie.DaTrie.commonPrefixSearch (trie, text, pos)
                    val matchedSingle = ref false
                    val () =
                      List.app (fn (bLen, tid) =>
                        if bLen > 0 andalso pos + bLen <= n then
                          case edgeScore tid of
                            SOME sc =>
                              if Real.isFinite sc then
                                let
                                  val cand = scPos + sc
                                  val dst = pos + bLen
                                in
                                  if Real.isFinite cand then
                                    (if bLen = charW then matchedSingle := true else ();
                                     if Array.sub (bestPrev, dst) < 0 orelse cand > Array.sub (bestScore, dst) then
                                       (Array.update (bestScore, dst, cand);
                                        Array.update (bestPrev, dst, pos);
                                        Array.update (bestTok, dst, tid))
                                     else ())
                                  else ()
                                end
                              else ()
                          | NONE => ()
                        else ()) matches
                    val () =
                      if not (!matchedSingle) then
                        let
                          val dst = pos + charW
                          val cand = scPos + safeUnkScore
                        in
                          if Real.isFinite cand
                             andalso (Array.sub (bestPrev, dst) < 0 orelse cand > Array.sub (bestScore, dst))
                          then
                            (Array.update (bestScore, dst, cand);
                             Array.update (bestPrev, dst, pos);
                             Array.update (bestTok, dst, ~2))
                          else ()
                        end
                      else ()
                  in
                    dp (pos + charW)
                  end
                else
                  dp (pos + charW)
              end
          val () = dp 0

          fun backtrack (pos, acc) =
            if pos <= 0 then acc
            else
              let
                val prev = Array.sub (bestPrev, pos)
                val tid = Array.sub (bestTok, pos)
              in
                if prev < 0 then
                  NlpError.fail (NlpError.Model, errMsg)
                else
                  backtrack (prev, (tid, prev, pos) :: acc)
              end
        in
          backtrack (n, [])
        end
    end

  (* ---- SentencePiece double-array charmap validation & lookup ---- *)

  fun unitOffset (u : Word32.word) : Word32.word =
    let
      val base = Word32.>> (u, 0w10)
    in
      if Word32.andb (u, 0wx200) <> 0w0 then Word32.<< (base, 0w3) else base
    end

  fun validatePrecompiled (limits : NlpLimits.t) (bytes : Word8Vector.vector)
      : precompiled_charmap =
    let
      val total = Word8Vector.length bytes
      val () = NlpLimits.checkCap ("decompressedBytes", #maxDecompressedBytes limits, total)
      val () =
        if total < 4 then
          NlpError.fail (NlpError.Format, "precompiled_charsmap too short")
        else ()
      val trieBlobSizeW = Binary.getU32LE (bytes, 0)
      val trieBlobSizeInf = Word32.toLargeInt trieBlobSizeW
      val () =
        if trieBlobSizeInf > IntInf.fromInt (#maxDecompressedBytes limits)
           orelse trieBlobSizeInf + IntInf.fromInt 4 > IntInf.fromInt total
        then
          NlpError.fail (NlpError.LimitExceeded, "precompiled_charsmap trie exceeds bounds")
        else ()
      val trieBlobSize = IntInf.toInt trieBlobSizeInf
      val () =
        if trieBlobSize < 4 orelse trieBlobSize mod 4 <> 0 then
          NlpError.fail (NlpError.Format, "precompiled_charsmap trie size not multiple of 4")
        else ()
      val numUnits = trieBlobSize div 4
      val units = Vector.tabulate (numUnits, fn i => Binary.getU32LE (bytes, 4 + i * 4))
      val poolLen = total - 4 - trieBlobSize
      val pool =
        CharVector.tabulate (poolLen, fn i =>
          Char.chr (Word8.toInt (Word8Vector.sub (bytes, 4 + trieBlobSize + i))))

      fun validateLeaf (nodePos : int) : unit =
        let
          val leaf = Vector.sub (units, nodePos)
        in
          if Word32.andb (leaf, 0wx80000000) = 0w0 then
            NlpError.fail (NlpError.Format, "precompiled_charsmap leaf missing value flag")
          else
            let
              val poolOffInf = Word32.toLargeInt (Word32.andb (leaf, 0wx7FFFFFFF))
              fun findNul i =
                if i >= poolLen then
                  NlpError.fail (NlpError.Format, "precompiled_charsmap pool string missing NUL terminator")
                else if String.sub (pool, i) = #"\000" then ()
                else findNul (i + 1)
            in
              if IntInf.< (poolOffInf, IntInf.fromInt 0)
                 orelse IntInf.>= (poolOffInf, IntInf.fromInt poolLen)
              then
                NlpError.fail (NlpError.Format, "precompiled_charsmap pool offset out of bounds")
              else
                findNul (IntInf.toInt poolOffInf)
            end
        end

      val u0 = Vector.sub (units, 0)
      val initPosW = unitOffset u0
      val () =
        if Word32.toLargeInt initPosW >= IntInf.fromInt numUnits then
          NlpError.fail (NlpError.Format, "precompiled_charsmap root offset out of bounds")
        else ()
      val initPos = Word32.toInt initPosW
      val () =
        if Word32.andb (u0, 0wx100) <> 0w0 then validateLeaf initPos else ()

      val state = Array.array (numUnits, 0)
      datatype dfs_frame = Enter of int | Exit of int
      fun dfs [] = ()
        | dfs (Exit p :: stk) =
            (Array.update (state, p, 2); dfs stk)
        | dfs (Enter nodePos :: stk) =
            let
              val st = Array.sub (state, nodePos)
            in
              if st = 1 then
                NlpError.fail (NlpError.Format, "cyclic transition in precompiled_charsmap")
              else if st = 2 then
                dfs stk
              else
                let
                  val () = Array.update (state, nodePos, 1)
                  val nodePosW = Word32.fromInt nodePos
                  fun collectEdges (c, acc) =
                    if c >= 256 then acc
                    else
                      let
                        val nextPosW = Word32.xorb (nodePosW, Word32.fromInt c)
                      in
                        if Word32.toLargeInt nextPosW >= IntInf.fromInt numUnits then
                          collectEdges (c + 1, acc)
                        else
                          let
                            val nextPos = Word32.toInt nextPosW
                            val u = Vector.sub (units, nextPos)
                          in
                            if Word32.andb (u, 0wx800000FF) <> Word32.fromInt c then
                              collectEdges (c + 1, acc)
                            else
                              let
                                val nextNodeW = Word32.xorb (nextPosW, unitOffset u)
                              in
                                if Word32.toLargeInt nextNodeW >= IntInf.fromInt numUnits then
                                  NlpError.fail (
                                    NlpError.Format,
                                    "out-of-bounds transition in precompiled_charsmap"
                                  )
                                else
                                  let
                                    val nextNode = Word32.toInt nextNodeW
                                  in
                                    if Word32.andb (u, 0wx100) <> 0w0 then
                                      validateLeaf nextNode
                                    else ();
                                    collectEdges (c + 1, Enter nextNode :: acc)
                                  end
                              end
                          end
                      end
                  val children = collectEdges (1, [])
                in
                  dfs (children @ (Exit nodePos :: stk))
                end
            end
      val () = dfs [Enter initPos]
    in
      {units = units, pool = pool}
    end

  fun validatePrecompiledOpt (limits : NlpLimits.t) (bytes : Word8Vector.vector)
      : precompiled_charmap option =
    if Word8Vector.length bytes = 0 then NONE
    else SOME (validatePrecompiled limits bytes)

  fun precompiledPrefixSearch ({units, pool} : precompiled_charmap, text : string, startByte : int)
      : (int * string) option =
    let
      val trieLen = Vector.length units
      val textLen = String.size text
      val poolLen = String.size pool
      fun readCString off =
        if off < 0 orelse off >= poolLen then
          NlpError.fail (NlpError.Format, "precompiled_charsmap pool offset out of bounds")
        else
          let
            fun findEnd i =
              if i >= poolLen then i
              else if String.sub (pool, i) = #"\000" then i
              else findEnd (i + 1)
            val endIdx = findEnd off
          in
            String.substring (pool, off, endIdx - off)
          end
    in
      if trieLen = 0 orelse startByte >= textLen then NONE
      else
        let
          val initPosW = unitOffset (Vector.sub (units, 0))
          fun step (i, nodePosW, best) =
            if i >= textLen then best
            else
              let
                val c = Char.ord (String.sub (text, i))
              in
                if c = 0 then best
                else
                  let
                    val nextPosW = Word32.xorb (nodePosW, Word32.fromInt c)
                  in
                    if Word32.toLargeInt nextPosW >= IntInf.fromInt trieLen then best
                    else
                      let
                        val u = Vector.sub (units, Word32.toInt nextPosW)
                      in
                        if Word32.andb (u, 0wx800000FF) <> Word32.fromInt c then best
                        else
                          let
                            val nextNodeW = Word32.xorb (nextPosW, unitOffset u)
                          in
                            if Word32.toLargeInt nextNodeW >= IntInf.fromInt trieLen then best
                            else
                              let
                                val best' =
                                  if Word32.andb (u, 0wx100) <> 0w0 then
                                    let
                                      val leaf = Vector.sub (units, Word32.toInt nextNodeW)
                                    in
                                      if Word32.andb (leaf, 0wx80000000) <> 0w0 then
                                        let
                                          val poolOffInf = Word32.toLargeInt (Word32.andb (leaf, 0wx7FFFFFFF))
                                        in
                                          if IntInf.< (poolOffInf, IntInf.fromInt poolLen) then
                                            SOME (i + 1, readCString (IntInf.toInt poolOffInf))
                                          else
                                            NlpError.fail (NlpError.Format, "precompiled_charsmap pool offset out of bounds")
                                        end
                                      else best
                                    end
                                  else best
                              in
                                step (i + 1, nextNodeW, best')
                              end
                          end
                      end
                  end
              end
        in
          if Word32.toLargeInt initPosW >= IntInf.fromInt trieLen then NONE
          else step (startByte, initPosW, NONE)
        end
    end
end
