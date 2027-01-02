(* The code buffer (a64_buffer_sig.sml): words in an array of bytes that
   doubles when it fills, and beside them the references to labels, each at
   its word. An instruction has one size, so where the code is short enough
   for every reference to reach -- nearly every function's -- `finish`
   writes them where they are. Else the references grow, in order and only
   ever, until each reaches, and the code is copied out with their longer
   forms in place. Offsets within one buffer are ints.

   Implements: A64_BUFFER *)
structure A64Buffer :> A64_BUFFER =
struct
  structure A = A64

  type result = {code : Word8Vector.vector, fixups : A.fixup list, labelOffset : A.label -> int option,
                 grown : int, passes : int}

  (* a reference to a label: where its word is, the kind of its field, the
     word with the field empty, the label and what is added to it *)
  type reference = {pos : int, kind : A.fixkind, word : Word32.word, label : int, add : int}

  (* plain: the length the buffer had once its last instruction that names
     nothing was put in, ~1 where a label or data came after it; word, that
     instruction *)
  type t = {code : Word8Array.array ref, len : int ref, references : reference list ref, fixups : A.fixup list ref,
            labels : int array ref, nlabels : int ref, plain : int ref, word : Word32.word ref}

  fun bad s = raise A.Encode s

  fun new () : t =
    {code = ref (Word8Array.array (4096, 0w0)), len = ref 0, references = ref [], fixups = ref [],
     labels = ref (Array.array (64, ~1)), nlabels = ref 0, plain = ref ~1, word = ref 0w0}

  fun clear ({len, references, fixups, nlabels, plain, ...} : t) =
    (len := 0; references := []; fixups := []; nlabels := 0; plain := ~1)

  fun newLabel ({labels, nlabels, ...} : t) =
    let val n = !nlabels val a = !labels
    in
      if n < Array.length a then ()
      else
        let
          val cap = Array.length a
          val cap' = if cap >= Array.maxLen then bad "too many labels"
                     else if cap > Array.maxLen div 2 then Array.maxLen
                     else 2 * cap
          val a' = Array.array (cap', ~1)
        in Array.copy {src = a, dst = a', di = 0}; labels := a' end;
      Array.update (!labels, n, ~1);
      nlabels := n + 1;
      n
    end
  fun check ({nlabels, ...} : t, l) =
    if l < 0 orelse l >= !nlabels then bad ("label " ^ Int.toString l ^ " is not of this buffer") else ()
  fun bind (b as {len, labels, plain, ...} : t, l) =
    (check (b, l);
     if Array.sub (!labels, l) >= 0 then bad ("label " ^ Int.toString l ^ " is bound twice") else ();
     Array.update (!labels, l, !len);
     plain := ~1)
  fun here b = let val l = newLabel b in bind (b, l); l end

  (* room for n more bytes *)
  fun room ({code, len, ...} : t, n) =
    let val a = !code val cap = Word8Array.length a
    in
      if n <= cap - !len then ()
      else
        let
          val need = if n > Word8Array.maxLen - !len then bad "buffer too large" else !len + n
          fun size c =
            if c >= need then c
            else if c > Word8Array.maxLen div 2 then Word8Array.maxLen
            else size (2 * c)
          val start = if cap > Word8Array.maxLen div 2 then Word8Array.maxLen else 2 * cap
          val a' = Word8Array.array (size start, 0w0)
        in Word8ArraySlice.copy {src = Word8ArraySlice.slice (a, 0, SOME (!len)), dst = a', di = 0}; code := a' end
    end

  (* a word, little-endian *)
  fun put (a, p, w : Word32.word) =
    let
      val low = Word32.toInt (Word32.andb (w, 0wxFFFF))
      val high = Word32.toInt (Word32.>> (w, 0w16))
    in
      Word8Array.update (a, p, Word8.fromInt low); Word8Array.update (a, p + 1, Word8.fromInt (low div 256));
      Word8Array.update (a, p + 2, Word8.fromInt high); Word8Array.update (a, p + 3, Word8.fromInt (high div 256))
    end

  fun append (b as {code, len, ...} : t, w) =
    let val p = !len
    in if p <= Word8Array.length (!code) - 4 then () else room (b, 4); put (!code, p, w); len := p + 4 end

  fun left (b as {len, references, fixups, ...} : t, w, {kind, referent, addend, ...} : A.fixup) =
    case referent of
      A.ToLabel l =>
        (check (b, l); references := {pos = !len, kind = kind, word = w, label = l, add = addend} :: !references)
    | A.ToSymbol _ => fixups := {offset = !len, kind = kind, referent = referent, addend = addend} :: !fixups

  fun emit (b as {len, plain, word, ...} : t, i) =
    case A.encode i of
      (w, NONE) => (append (b, w); plain := !len; word := w)
    | (w, SOME f) =>
        ((case #referent f of A.ToLabel l => check (b, l) | A.ToSymbol _ => ());
         room (b, 4);
         left (b, w, f);
         append (b, w);
         plain := ~1)

  fun last ({len, plain, word, ...} : t) = if !plain = !len then SOME (!word) else NONE
  fun drop ({len, plain, ...} : t) =
    if !plain = !len then (len := !len - 4; plain := ~1) else bad "no instruction to take away"

  fun bytes (b as {code, len, plain, ...} : t, v) =
    let
      val n = Word8Vector.length v
      val pad = (4 - n mod 4) mod 4
      val m = if pad > Word8Array.maxLen - n then bad "buffer too large" else n + pad
      fun zeros i = if i < m then (Word8Array.update (!code, !len + i, 0w0); zeros (i + 1)) else ()
    in room (b, m); Word8Array.copyVec {src = v, dst = !code, di = !len}; zeros n; len := !len + m; plain := ~1 end

  fun data (b as {plain, ...} : t, kind, referent, add) =
    let
      val n = case kind of A.ABS64 => 2 | A.PREL64 => 2 | A.ABS32 => 1 | A.PREL32 => 1
                         | _ => bad ("a datum of the kind " ^ A.fixkindName kind)
    in
      (case referent of A.ToLabel l => check (b, l) | A.ToSymbol _ => ());
      room (b, 4 * n);
      left (b, 0w0, {offset = 0, kind = kind, referent = referent, addend = add});
      append (b, 0w0);
      if n = 2 then append (b, 0w0) else ();
      plain := ~1
    end

  val minCond19 = IntInf.fromInt (~0x100000)
  val maxCond19 = IntInf.fromInt 0xFFFFC
  val minTst14 = IntInf.fromInt (~0x8000)
  val maxTst14 = IntInf.fromInt 0x7FFC
  val minAdr21 = IntInf.fromInt (~0x100000)
  val maxAdr21 = IntInf.fromInt 0xFFFFF
  val minAdr16 = IntInf.fromInt (~51367936)
  val maxAdr16 = IntInf.fromInt 51367935
  val minInt32 = IntInf.~ (IntInf.pow (IntInf.fromInt 2, 31))
  val maxInt32 = IntInf.- (IntInf.pow (IntInf.fromInt 2, 31), IntInf.fromInt 1)
  val branchWord = #1 (A.encode (A.B (A.Int 0)))

  (* whether a reference whose kind has another form reaches without growing *)
  fun fits (kind, pos, target, add) =
    if add = 0 then
      let val d = target - pos
      in
        case kind of
          A.CONDBR19 => d >= ~0x100000 andalso d <= 0xFFFFC
        | A.TSTBR14 => d >= ~0x8000 andalso d <= 0x7FFC
        | A.ADR_PREL_LO21 => d >= ~0x100000 andalso d <= 0xFFFFF
        | _ => true
      end
    else
      case kind of
        A.CONDBR19 =>
          let val d = IntInf.- (IntInf.+ (IntInf.fromInt target, IntInf.fromInt add), IntInf.fromInt pos)
          in IntInf.>= (d, minCond19) andalso IntInf.<= (d, maxCond19) end
      | A.TSTBR14 =>
          let val d = IntInf.- (IntInf.+ (IntInf.fromInt target, IntInf.fromInt add), IntInf.fromInt pos)
          in IntInf.>= (d, minTst14) andalso IntInf.<= (d, maxTst14) end
      | A.ADR_PREL_LO21 =>
          let val d = IntInf.- (IntInf.+ (IntInf.fromInt target, IntInf.fromInt add), IntInf.fromInt pos)
          in IntInf.>= (d, minAdr21) andalso IntInf.<= (d, maxAdr21) end
      | _ => true

  fun isAlwaysBranch word = Word32.andb (word, 0wxFF00000F) = 0wx5400000E

  (* what the longer form has beyond the one word *)
  fun growth (kind, word) =
    case kind of
      A.ADR_PREL_LO21 => if Word32.andb (word, 0w31) = 0w31 then 0 else 12
    | A.CONDBR19 => if isAlwaysBranch word then 0 else 4
    | _ => 4

  (* the longer form, at offset at, of a reference whose label + addend is t *)
  fun long (out, at, {kind, word, ...} : reference, t : IntInf.int) =
    let
      fun one i = #1 (A.encode i)
      val at' = IntInf.fromInt at
    in
      case kind of
        A.ADR_PREL_LO21 =>
          let
            val d = Word32.toInt (Word32.andb (word, 0w31))
            val dist = IntInf.- (t, at')
          in
            if d = 31 then put (out, at, one A.Nop)
            else if d = 16 then
              if IntInf.< (dist, minAdr16) orelse IntInf.> (dist, maxAdr16)
              then bad ("R_AARCH64_ADR_PREL_LO21: address in x16 " ^ IntInf.toString dist ^ " bytes away does not reach")
              else
                let
                  val k = IntInf.toInt dist
                  val (op', mag) = if k >= 0 then (A.ADD, k) else (A.SUB, ~ k)
                  val q1 = Int.min (4095, mag div 4096)
                  val m1 = mag - q1 * 4096
                  val q2 = Int.min (4095, m1 div 4096)
                  val m2 = m1 - q2 * 4096
                  val q3 = Int.min (4095, m2 div 4096)
                  val r0 = m2 - q3 * 4096
                  val r = if k >= 0 then r0 else ~ r0
                  fun step q = if q = 0 then one A.Nop else one (A.Arith (op', A.X, 16, 16, A.ImmHi q))
                in
                  put (out, at, one (A.Adr (16, A.Int r)));
                  put (out, at + 4, step q1);
                  put (out, at + 8, step q2);
                  put (out, at + 12, step q3)
                end
            else if IntInf.< (dist, minInt32) orelse IntInf.> (dist, maxInt32)
            then bad ("R_AARCH64_ADR_PREL_LO21: " ^ IntInf.toString dist ^ " bytes away, which does not reach")
            else
              (* adr d, .; movz w16, #low; movk w16, #high, lsl 16; add d, d, w16, sxtw *)
              let
                val k = Word32.fromLargeInt dist
                fun half n = Word32.toInt (Word32.andb (Word32.>> (k, n), 0wxFFFF))
              in
                put (out, at, one (A.Adr (d, A.Int 0)));
                put (out, at + 4, one (A.Wide (A.MOVZ, A.W, 16, half 0w0, 0)));
                put (out, at + 8, one (A.Wide (A.MOVK, A.W, 16, half 0w16, 16)));
                put (out, at + 12, one (A.Arith (A.ADD, A.X, d, d, A.Extended (16, A.SXTW, 0))))
              end
          end
      | _ =>
          if kind = A.CONDBR19 andalso isAlwaysBranch word then
            put (out, at, A.relocate (A.JUMP26, branchWord, at', t))
          else
            (* the opposite condition, a bit of the word (b.cond: bit 0; cbz, tbz: bit 24), over a branch *)
            let
              val opposite = Word32.xorb (word, if Word32.andb (word, 0wxFF000000) = 0wx54000000 then 0w1 else 0wx01000000)
            in
              put (out, at, A.fill (kind, opposite, 0, 8));
              put (out, at + 4, A.relocate (A.JUMP26, branchWord, IntInf.fromInt (at + 4), t))
            end
    end

  fun isLocalKind kind =
    case kind of
      A.CALL26 => true | A.JUMP26 => true | A.CONDBR19 => true | A.TSTBR14 => true
    | A.LD_PREL_LO19 => true | A.ADR_PREL_LO21 => true | A.PREL32 => true
    | _ => false

  fun mergeFixups (xs : A.fixup list, ys : A.fixup list, acc : A.fixup list) : A.fixup list =
    case (xs, ys) of
      ([], _) => List.revAppend (acc, ys)
    | (_, []) => List.revAppend (acc, xs)
    | (x :: xs', y :: ys') =>
        if #offset x <= #offset y then mergeFixups (xs', ys, x :: acc)
        else mergeFixups (xs, ys', y :: acc)

  fun patchWord (kind, word, at, target, add) =
    if add = 0 then A.fill (kind, word, at, target)
    else A.relocate (kind, word, IntInf.fromInt at, IntInf.+ (IntInf.fromInt target, IntInf.fromInt add))

  fun finish ({code, len, references, fixups, labels, nlabels, ...} : t) : result =
    let
      val labels = !labels and nl = !nlabels
      val total = !len
      fun bound l = Array.sub (labels, l) >= 0
      (* the references in order, but those to a label never bound and those
         of data or page-relative forms that a linker is to fill *)
      fun local' ({kind, label, ...} : reference) = bound label andalso isLocalKind kind
      val (mine, others) = List.partition local' (List.rev (!references))
      val needGrow =
        List.exists (fn {pos, kind, label, add, ...} : reference =>
                       not (fits (kind, pos, Array.sub (labels, label), add))) mine
      fun kept at =
        let
          val syms = List.map (fn {offset, kind, referent, addend} : A.fixup =>
                                 {offset = at offset, kind = kind, referent = referent, addend = addend})
                              (List.rev (!fixups))
          val labs = List.map (fn {pos, kind, label, add, ...} : reference =>
                                 {offset = at pos, kind = kind, referent = A.ToLabel label, addend = add})
                              others
        in mergeFixups (syms, labs, []) end
      fun makeLookup (vec : int vector) l =
        if l >= 0 andalso l < nl then
          let val p = Vector.sub (vec, l) in if p >= 0 then SOME p else NONE end
        else NONE
    in
      if not needGrow then
        let
          val a = !code
          val labelPos = Vector.tabulate (nl, fn l => Array.sub (labels, l))
        in
          List.app (fn {pos, kind, word, label, add} : reference =>
                      put (a, pos, patchWord (kind, word, pos, Array.sub (labels, label), add))) mine;
          {code = Word8ArraySlice.vector (Word8ArraySlice.slice (a, 0, SOME total)), fixups = kept (fn p => p),
           labelOffset = makeLookup labelPos, grown = 0, passes = 0}
        end
      else
        let
          val refs = Vector.fromList mine
          val n = Vector.length refs
          val grew = Array.array (n, false)
          (* before.(i): what the references before the ith have grown by *)
          val before' = Array.array (n + 1, 0)
          (* the first reference at or past a place of the buffer *)
          fun index (p, lo, hi) =
            if lo >= hi then lo
            else
              let val m = lo + (hi - lo) div 2
              in if #pos (Vector.sub (refs, m)) < p then index (p, m + 1, hi) else index (p, lo, m) end
          fun moved p = p + Array.sub (before', index (p, 0, n))
          val labelRef = Array.tabulate (nl, fn l => if bound l then index (Array.sub (labels, l), 0, n) else 0)
          fun labelAt l = Array.sub (labels, l) + Array.sub (before', Array.sub (labelRef, l))
          val passes = ref 0
          fun pass () =
            let
              val changed = ref false
              fun sum (i, c) =
                (Array.update (before', i, c);
                 if i < n then
                   let
                     val r = Vector.sub (refs, i)
                     val g = if Array.sub (grew, i) then growth (#kind r, #word r) else 0
                   in
                     if g > Word8Array.maxLen - total - c then bad "buffer too large"
                     else sum (i + 1, c + g)
                   end
                 else ())
              val () = sum (0, 0)
              val () =
                Vector.appi (fn (i, {pos, kind, label, add, ...} : reference) =>
                               if Array.sub (grew, i) then ()
                               else if not (fits (kind, pos + Array.sub (before', i), labelAt label, add))
                               then (Array.update (grew, i, true); changed := true) else ()) refs
            in passes := !passes + 1; !changed end
          fun loop () = if pass () then loop () else ()
          val () = loop ()
          val out = Word8Array.array (total + Array.sub (before', n), 0w0)
          val a = !code
          fun copy (from, to, at) =
            if to > from then Word8ArraySlice.copy {src = Word8ArraySlice.slice (a, from, SOME (to - from)), dst = out, di = at} else ()
          val lastPos =
            Vector.foldli (fn (i, r as {pos, kind, word, label, add} : reference, from) =>
                             let
                               val at = pos + Array.sub (before', i)
                               val target = labelAt label
                             in
                               copy (from, pos, from + Array.sub (before', i));
                               if Array.sub (grew, i) then
                                 long (out, at, r, IntInf.+ (IntInf.fromInt target, IntInf.fromInt add))
                               else put (out, at, patchWord (kind, word, at, target, add));
                               pos + 4
                             end) 0 refs
          val labelPos = Vector.tabulate (nl, fn l => if bound l then labelAt l else ~1)
        in
          copy (lastPos, total, lastPos + Array.sub (before', n));
          {code = Word8Array.vector out, fixups = kept moved,
           labelOffset = makeLookup labelPos,
           grown = Array.foldl (fn (g, k) => if g then k + 1 else k) 0 grew, passes = !passes}
        end
    end
end
