(* Shared Snowball UTF-8 scalar cursor, region, replacement, and among-trie engine
   (docs/plans/lib/nlp.md, M7). Internal helper for `Stemmer`. *)
structure StemmerSnowballEnv =
struct
  type env = {
    p : int array ref,
    cap : int ref,
    l : int ref,
    c : int ref,
    lb : int ref,
    bra : int ref,
    ket : int ref,
    ints : int array,
    bools : bool array,
    strs : int list array
  }

  datatype among_trie = Node of {
    hits : (int * (env -> bool) option) list,
    children : (int * among_trie) vector
  }

  type among_entry = string * int * (env -> bool) option

  fun utf8ToList (s : string) : int list =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            go (i + w, cp :: acc)
          end
    in
      go (0, [])
    end

  fun listToUtf8 (cs : int list) : string =
    let
      val buf = CharBuf.new (List.length cs * 2)
      fun push cp =
        if cp < 0x80 then CharBuf.pushChar (buf, Char.chr cp)
        else CharBuf.pushString (buf, Utf8.encode cp)
    in
      List.app push cs;
      CharBuf.toString buf
    end

  fun newEnv (s : string, numInts : int, numBools : int, numStrs : int) : env =
    let
      val nBytes = String.size s
      val initCap = if nBytes + 16 < 32 then 32 else nBytes + 16
      val arr = Array.array (initCap, 0)
      fun fill (i, len) =
        if i >= nBytes then len
        else
          let
            val (cp, w) = Utf8.next (s, i)
          in
            Array.update (arr, len, cp);
            fill (i + w, len + 1)
          end
      val len = fill (0, 0)
    in
      {
        p = ref arr,
        cap = ref initCap,
        l = ref len,
        c = ref 0,
        lb = ref 0,
        bra = ref 0,
        ket = ref len,
        ints = Array.array (numInts, 0),
        bools = Array.array (numBools, false),
        strs = Array.array (numStrs, [])
      }
    end

  fun finish (e : env) : string =
    let
      val arr = !(#p e)
      val len = !(#l e)
      val buf = CharBuf.new (len * 2)
      fun go i =
        if i >= len then CharBuf.toString buf
        else
          let
            val cp = Array.sub (arr, i)
          in
            if cp < 0x80 then CharBuf.pushChar (buf, Char.chr cp)
            else CharBuf.pushString (buf, Utf8.encode cp);
            go (i + 1)
          end
    in
      go 0
    end

  fun ensureCap (e : env, needed : int) : unit =
    let
      val curCap = !(#cap e)
    in
      if needed <= curCap then ()
      else
        let
          val newCap = if needed > curCap * 2 then needed else curCap * 2
          val oldArr = !(#p e)
          val len = !(#l e)
          val newArr = Array.array (newCap, 0)
          fun copy i =
            if i >= len then ()
            else (Array.update (newArr, i, Array.sub (oldArr, i)); copy (i + 1))
        in
          copy 0;
          #p e := newArr;
          #cap e := newCap
        end
    end

  fun getC (e : env) : int = !(#c e)
  fun setC (e : env, v : int) : unit = #c e := v
  fun getL (e : env) : int = !(#l e)
  fun getLb (e : env) : int = !(#lb e)
  fun setLb (e : env, v : int) : unit = #lb e := v
  fun getBra (e : env) : int = !(#bra e)
  fun setBra (e : env, v : int) : unit = #bra e := v
  fun getKet (e : env) : int = !(#ket e)
  fun setKet (e : env, v : int) : unit = #ket e := v
  fun toEnd (e : env) : unit = #c e := !(#l e)
  fun toStart (e : env) : unit = #c e := !(#lb e)

  fun getInt (e : env, idx : int) : int = Array.sub (#ints e, idx)
  fun setInt (e : env, idx : int, v : int) : unit = Array.update (#ints e, idx, v)
  fun getBool (e : env, idx : int) : bool = Array.sub (#bools e, idx)
  fun setBool (e : env, idx : int, v : bool) : unit = Array.update (#bools e, idx, v)
  fun getStr (e : env, idx : int) : int list = Array.sub (#strs e, idx)
  fun setStr (e : env, idx : int, v : int list) : unit = Array.update (#strs e, idx, v)

  fun charAt (e : env, idx : int) : int = Array.sub (!(#p e), idx)

  fun atLimit (e : env) : bool = !(#c e) >= !(#l e)
  fun atLimitB (e : env) : bool = !(#c e) <= !(#lb e)

  fun skip (e : env, n : int) : bool =
    let
      val nc = !(#c e) + n
    in
      if n >= 0 then
        if nc <= !(#l e) then (#c e := nc; true) else false
      else
        if nc >= !(#lb e) then (#c e := nc; true) else false
    end

  fun hop (e : env, n : int) : bool =
    if n < 0 then false else skip (e, n)

  fun hopB (e : env, n : int) : bool =
    if n < 0 then false else skip (e, ~n)

  fun inGrouping (e : env, g : int -> bool) : bool =
    let
      val c = !(#c e)
      val l = !(#l e)
    in
      if c >= l then false
      else if g (Array.sub (!(#p e), c)) then (#c e := c + 1; true)
      else false
    end

  fun outGrouping (e : env, g : int -> bool) : bool =
    let
      val c = !(#c e)
      val l = !(#l e)
    in
      if c >= l then false
      else if not (g (Array.sub (!(#p e), c))) then (#c e := c + 1; true)
      else false
    end

  fun inGroupingB (e : env, g : int -> bool) : bool =
    let
      val c = !(#c e)
      val lb = !(#lb e)
    in
      if c <= lb then false
      else if g (Array.sub (!(#p e), c - 1)) then (#c e := c - 1; true)
      else false
    end

  fun outGroupingB (e : env, g : int -> bool) : bool =
    let
      val c = !(#c e)
      val lb = !(#lb e)
    in
      if c <= lb then false
      else if not (g (Array.sub (!(#p e), c - 1))) then (#c e := c - 1; true)
      else false
    end

  fun goTo (e : env, pred : int -> bool) : bool =
    let
      val arr = !(#p e)
      val l = !(#l e)
      fun scan c =
        if c >= l then (#c e := c; false)
        else if pred (Array.sub (arr, c)) then (#c e := c; true)
        else scan (c + 1)
    in
      scan (!(#c e))
    end

  fun goPast (e : env, pred : int -> bool) : bool =
    if goTo (e, pred) then (#c e := !(#c e) + 1; true) else false

  fun goToB (e : env, pred : int -> bool) : bool =
    let
      val arr = !(#p e)
      val lb = !(#lb e)
      fun scan c =
        if c <= lb then (#c e := c; false)
        else if pred (Array.sub (arr, c - 1)) then (#c e := c; true)
        else scan (c - 1)
    in
      scan (!(#c e))
    end

  fun goPastB (e : env, pred : int -> bool) : bool =
    if goToB (e, pred) then (#c e := !(#c e) - 1; true) else false

  fun goToNon (e : env, pred : int -> bool) : bool =
    goTo (e, fn cp => not (pred cp))

  fun goPastNon (e : env, pred : int -> bool) : bool =
    goPast (e, fn cp => not (pred cp))

  fun goToNonB (e : env, pred : int -> bool) : bool =
    goToB (e, fn cp => not (pred cp))

  fun goPastNonB (e : env, pred : int -> bool) : bool =
    goPastB (e, fn cp => not (pred cp))

  fun doCmd (e : env, f : env -> bool) : bool =
    let
      val c0 = !(#c e)
      val _ = f e
      val l = !(#l e)
    in
      #c e := (if c0 > l then l else c0);
      true
    end

  fun doCmdB (e : env, f : env -> bool) : bool =
    let
      val m0 = !(#l e) - !(#c e)
      val _ = f e
      val nc = !(#l e) - m0
      val lb = !(#lb e)
    in
      #c e := (if nc < lb then lb else nc);
      true
    end

  fun testCmd (e : env, f : env -> bool) : bool =
    let
      val c0 = !(#c e)
      val ok = f e
      val l = !(#l e)
    in
      #c e := (if c0 > l then l else c0);
      ok
    end

  fun testCmdB (e : env, f : env -> bool) : bool =
    let
      val m0 = !(#l e) - !(#c e)
      val ok = f e
      val nc = !(#l e) - m0
      val lb = !(#lb e)
    in
      #c e := (if nc < lb then lb else nc);
      ok
    end

  fun tryCmd (e : env, f : env -> bool) : bool =
    let
      val c0 = !(#c e)
    in
      if f e then true
      else
        let val l = !(#l e)
        in #c e := (if c0 > l then l else c0); true end
    end

  fun tryCmdB (e : env, f : env -> bool) : bool =
    let
      val m0 = !(#l e) - !(#c e)
    in
      if f e then true
      else
        let
          val nc = !(#l e) - m0
          val lb = !(#lb e)
        in
          #c e := (if nc < lb then lb else nc);
          true
        end
    end

  fun repeatCmd (e : env, f : env -> bool) : bool =
    let
      val c0 = !(#c e)
      val l0 = !(#l e)
    in
      if f e then
        if !(#c e) = c0 andalso !(#l e) = l0 then true
        else repeatCmd (e, f)
      else
        let val l = !(#l e)
        in #c e := (if c0 > l then l else c0); true end
    end

  fun atleastCmd (e : env, n : int, f : env -> bool) : bool =
    let
      fun need k =
        if k <= 0 then repeatCmd (e, f)
        else
          let
            val c0 = !(#c e)
            val l0 = !(#l e)
          in
            if f e then
              if !(#c e) = c0 andalso !(#l e) = l0 then false
              else need (k - 1)
            else false
          end
    in
      need n
    end

  fun eqList (e : env, pat : int list) : bool =
    let
      val c0 = !(#c e)
      val l = !(#l e)
      val arr = !(#p e)
      fun check (i, []) = (#c e := i; true)
        | check (i, x :: xs) =
            if i >= l orelse Array.sub (arr, i) <> x then false
            else check (i + 1, xs)
    in
      check (c0, pat)
    end

  fun eqListB (e : env, pat : int list) : bool =
    let
      val c0 = !(#c e)
      val lb = !(#lb e)
      val arr = !(#p e)
      val plen = List.length pat
      val start = c0 - plen
      fun check (i, []) = (#c e := start; true)
        | check (i, x :: xs) =
            if Array.sub (arr, i) <> x then false
            else check (i + 1, xs)
    in
      if start < lb then false else check (start, pat)
    end

  fun eqS (e : env, s : string) : bool = eqList (e, utf8ToList s)
  fun eqSB (e : env, s : string) : bool = eqListB (e, utf8ToList s)

  fun replaceS (e : env, cBra : int, cKet : int, rep : int list) : int =
    let
      val oldLen = !(#l e)
      val repLen = List.length rep
      val adj = repLen - (cKet - cBra)
    in
      if adj > 0 then ensureCap (e, oldLen + adj) else ();
      let
        val arr = !(#p e)
        fun shiftRight i =
          if i < cKet then ()
          else (Array.update (arr, i + adj, Array.sub (arr, i)); shiftRight (i - 1))
        fun shiftLeft i =
          if i >= oldLen then ()
          else (Array.update (arr, i + adj, Array.sub (arr, i)); shiftLeft (i + 1))
        fun writeRep (i, []) = ()
          | writeRep (i, x :: xs) = (Array.update (arr, i, x); writeRep (i + 1, xs))
      in
        if adj > 0 then shiftRight (oldLen - 1)
        else if adj < 0 then shiftLeft cKet
        else ();
        writeRep (cBra, rep);
        #l e := oldLen + adj;
        if !(#c e) >= cKet then #c e := !(#c e) + adj
        else if !(#c e) > cBra then #c e := cBra
        else ();
        adj
      end
    end

  fun insertList (e : env, cBra : int, cKet : int, rep : int list) : unit =
    let
      val adj = replaceS (e, cBra, cKet, rep)
    in
      if cBra <= !(#bra e) then #bra e := !(#bra e) + adj else ();
      if cBra <= !(#ket e) then #ket e := !(#ket e) + adj else ()
    end

  fun insertS (e : env, cBra : int, cKet : int, s : string) : unit =
    insertList (e, cBra, cKet, utf8ToList s)

  fun sliceFromList (e : env, rep : int list) : unit =
    let
      val cBra = !(#bra e)
      val cKet = !(#ket e)
      val _ = replaceS (e, cBra, cKet, rep)
    in
      ()
    end

  fun sliceFrom (e : env, s : string) : unit =
    sliceFromList (e, utf8ToList s)

  fun sliceDel (e : env) : unit = sliceFromList (e, [])

  fun sliceTo (e : env) : int list =
    let
      val cBra = !(#bra e)
      val cKet = !(#ket e)
      val arr = !(#p e)
      fun collect (i, acc) =
        if i >= cKet then List.rev acc
        else collect (i + 1, Array.sub (arr, i) :: acc)
    in
      collect (cBra, [])
    end

  fun buildTrieFromPairs (items : (int list * int * (env -> bool) option) list) : among_trie =
    let
      fun splitEmpty (xs : (int list * int * (env -> bool) option) list) =
        let
          fun go ([], hits, rest) = (List.rev hits, rest)
            | go (([], r, c) :: t, hits, rest) = go (t, (r, c) :: hits, rest)
            | go ((k :: ks, r, c) :: t, hits, rest) = go (t, hits, (k, (ks, r, c)) :: rest)
        in
          go (xs, [], [])
        end
      val (hits, keyed) = splitEmpty items
      val sorted = ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) keyed
      fun groupKey [] = []
        | groupKey ((k, v) :: rest) =
            let
              fun takeSame ([], acc) = (List.rev acc, [])
                | takeSame ((k', v') :: t, acc) =
                    if k' = k then takeSame (t, v' :: acc)
                    else (List.rev acc, (k', v') :: t)
              val (same, rem) = takeSame (rest, [v])
            in
              (k, buildTrieFromPairs same) :: groupKey rem
            end
    in
      Node {hits = hits, children = Vector.fromList (groupKey sorted)}
    end

  fun compileAmong (entries : among_entry list) : among_trie =
    buildTrieFromPairs (List.map (fn (s, r, c) => (utf8ToList s, r, c)) entries)

  fun compileAmongB (entries : among_entry list) : among_trie =
    buildTrieFromPairs (List.map (fn (s, r, c) => (List.rev (utf8ToList s), r, c)) entries)

  fun lookupChild (children : (int * among_trie) vector, key : int) : among_trie option =
    let
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, node) = Vector.sub (children, mid)
          in
            if key < k then bsearch (lo, mid - 1)
            else if key > k then bsearch (mid + 1, hi)
            else SOME node
          end
    in
      bsearch (0, Vector.length children - 1)
    end

  fun tryCandidates (e : env, c0 : int, cands : (int * (int * (env -> bool) option) list) list) : int option =
    let
      fun tryHits (_, []) = NONE
        | tryHits (cAfter, (r, condOpt) :: rest) =
            (case condOpt of
               NONE => (#c e := cAfter; SOME r)
             | SOME condFn =>
                 (#c e := cAfter;
                  if condFn e then SOME r else tryHits (cAfter, rest)))
      fun loop [] = (#c e := c0; NONE)
        | loop ((cAfter, hits) :: rest) =
            case tryHits (cAfter, hits) of
              SOME r => SOME r
            | NONE => loop rest
    in
      loop cands
    end

  fun findAmong (e : env, root : among_trie) : int option =
    let
      val c0 = !(#c e)
      val l = !(#l e)
      val arr = !(#p e)
      fun walk (Node {hits, children}, i, acc) =
        let
          val acc' = if List.null hits then acc else (i, hits) :: acc
        in
          if i >= l then acc'
          else
            case lookupChild (children, Array.sub (arr, i)) of
              NONE => acc'
            | SOME child => walk (child, i + 1, acc')
        end
    in
      tryCandidates (e, c0, walk (root, c0, []))
    end

  fun findAmongB (e : env, root : among_trie) : int option =
    let
      val c0 = !(#c e)
      val lb = !(#lb e)
      val arr = !(#p e)
      fun walk (Node {hits, children}, i, acc) =
        let
          val acc' = if List.null hits then acc else (i, hits) :: acc
        in
          if i <= lb then acc'
          else
            case lookupChild (children, Array.sub (arr, i - 1)) of
              NONE => acc'
            | SOME child => walk (child, i - 1, acc')
        end
    in
      tryCandidates (e, c0, walk (root, c0, []))
    end

  fun amongSlice (e : env, root : among_trie) : int option =
    (setBra (e, getC e);
     case findAmong (e, root) of
       NONE => NONE
     | SOME r => (setKet (e, getC e); SOME r))

  fun amongSliceB (e : env, root : among_trie) : int option =
    (setKet (e, getC e);
     case findAmongB (e, root) of
       NONE => NONE
     | SOME r => (setBra (e, getC e); SOME r))

  fun inRange (lo : int, hi : int) (cp : int) : bool =
    cp >= lo andalso cp <= hi

  fun inSet (cps : int list) : int -> bool =
    let
      val s = List.foldl (fn (cp, acc) => IntSet.add (acc, cp)) IntSet.empty cps
    in
      fn cp => IntSet.member (s, cp)
    end

  fun inRangesAndSet (ranges : (int * int) list, cps : int list) : int -> bool =
    let
      val s = List.foldl (fn (cp, acc) => IntSet.add (acc, cp)) IntSet.empty cps
      fun inR (_, []) = false
        | inR (cp, (lo, hi) :: rest) = (cp >= lo andalso cp <= hi) orelse inR (cp, rest)
    in
      fn cp => IntSet.member (s, cp) orelse inR (cp, ranges)
    end

  fun rewriteAll (e : env, step : int array * int * int -> int * int list) : unit =
    let
      val src = !(#p e)
      val len = !(#l e)
      val initCap = if len * 2 + 16 < 32 then 32 else len * 2 + 16
      val outCap = ref initCap
      val outArr = ref (Array.array (initCap, 0))
      val outLen = ref 0
      fun pushCp cp =
        let
          val n = !outLen
          val cap = !outCap
        in
          if n >= cap then
            let
              val newCap = cap * 2
              val oldA = !outArr
              val newA = Array.array (newCap, 0)
              fun cpLoop k =
                if k >= n then ()
                else (Array.update (newA, k, Array.sub (oldA, k)); cpLoop (k + 1))
            in
              cpLoop 0;
              outArr := newA;
              outCap := newCap
            end
          else ();
          Array.update (!outArr, n, cp);
          outLen := n + 1
        end
      fun loop i =
        if i >= len then ()
        else
          let
            val (nextI, emitted) = step (src, len, i)
            val safeNext = if nextI > i then nextI else i + 1
          in
            List.app pushCp emitted;
            loop safeNext
          end
    in
      loop 0;
      #p e := !outArr;
      #cap e := !outCap;
      #l e := !outLen;
      #c e := 0;
      #lb e := 0;
      #bra e := 0;
      #ket e := !outLen
    end

  fun rewriteTrie (e : env, root : among_trie, onHit : int -> int list option) : unit =
    let
      fun longestMatch (arr, len, i) =
        let
          fun walk (Node {hits, children}, pos, best) =
            let
              val best' =
                if pos > i andalso not (List.null hits) then
                  SOME (pos, #1 (List.hd hits))
                else best
            in
              if pos >= len then best'
              else
                case lookupChild (children, Array.sub (arr, pos)) of
                  NONE => best'
                | SOME child => walk (child, pos + 1, best')
            end
        in
          walk (root, i, NONE)
        end
    in
      rewriteAll (e, fn (arr, len, i) =>
        case longestMatch (arr, len, i) of
          SOME (endPos, code) =>
            (case onHit code of
               SOME rep => (endPos, rep)
             | NONE => (i + 1, [Array.sub (arr, i)]))
        | NONE => (i + 1, [Array.sub (arr, i)]))
    end
end
