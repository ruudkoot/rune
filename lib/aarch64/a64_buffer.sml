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

  fun newLabel ({labels, nlabels, ...} : t) =
    let val n = !nlabels val a = !labels
    in
      if n < Array.length a then ()
      else
        let val a' = Array.array (2 * Array.length a, ~1)
        in Array.copy {src = a, dst = a', di = 0}; labels := a' end;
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
    let val a = !code
    in
      if !len + n <= Word8Array.length a then ()
      else
        let
          fun size c = if c >= !len + n then c else size (2 * c)
          val a' = Word8Array.array (size (2 * Word8Array.length a), 0w0)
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

  fun append (b as {code, len, ...} : t, w) = (room (b, 4); put (!code, !len, w); len := !len + 4)

  fun left (b as {len, references, fixups, ...} : t, w, {kind, referent, addend, ...} : A.fixup) =
    case referent of
      A.ToLabel l =>
        (check (b, l); references := {pos = !len, kind = kind, word = w, label = l, add = addend} :: !references)
    | A.ToSymbol _ => fixups := {offset = !len, kind = kind, referent = referent, addend = addend} :: !fixups

  fun emit (b as {len, plain, word, ...} : t, i) =
    case A.encode i of
      (w, NONE) => (append (b, w); plain := !len; word := w)
    | (w, SOME f) => (left (b, w, f); append (b, w))

  fun last ({len, plain, word, ...} : t) = if !plain = !len then SOME (!word) else NONE
  fun drop ({len, plain, ...} : t) =
    if !plain = !len then (len := !len - 4; plain := ~1) else bad "no instruction to take away"

  fun bytes (b as {code, len, ...} : t, v) =
    let
      val n = Word8Vector.length v
      val m = (n + 3) div 4 * 4
      fun zeros i = if i < m then (Word8Array.update (!code, !len + i, 0w0); zeros (i + 1)) else ()
    in room (b, m); Word8Array.copyVec {src = v, dst = !code, di = !len}; zeros n; len := !len + m end

  fun data (b, kind, referent, add) =
    let
      val n = case kind of A.ABS64 => 2 | A.PREL64 => 2 | A.ABS32 => 1 | A.PREL32 => 1
                         | _ => bad ("a datum of the kind " ^ A.fixkindName kind)
    in
      left (b, 0w0, {offset = 0, kind = kind, referent = referent, addend = add});
      append (b, 0w0);
      if n = 2 then append (b, 0w0) else ()
    end

  (* how far a kind's field reaches, less a longer form's length for good
     measure; a kind that has no longer form reaches as far as a buffer goes *)
  fun reach kind =
    case kind of
      A.CONDBR19 => 0x100000 - 32 | A.ADR_PREL_LO21 => 0x100000 - 32 | A.TSTBR14 => 0x8000 - 32 | _ => 0x3FFFFFFF
  (* what the longer form has beyond the one word *)
  fun growth kind = case kind of A.ADR_PREL_LO21 => 12 | _ => 4

  (* the longer form, at offset at, of a reference whose label is at t *)
  fun long (out, at, {kind, word, ...} : reference, t) =
    case kind of
      A.ADR_PREL_LO21 =>
        (* adr d, .; movz x16, #low; movk x16, #high, lsl 16; add d, d, x16, sxtw *)
        let
          val d = Word32.toInt (Word32.andb (word, 0w31))
          val k = Word32.fromInt (t - at)
          fun one i = #1 (A.encode i)
          fun half n = Word32.toInt (Word32.andb (Word32.>> (k, n), 0wxFFFF))
        in
          put (out, at, one (A.Adr (d, A.Int 0)));
          put (out, at + 4, one (A.Wide (A.MOVZ, A.W, 16, half 0w0, 0)));
          put (out, at + 8, one (A.Wide (A.MOVK, A.W, 16, half 0w16, 16)));
          put (out, at + 12, one (A.Arith (A.ADD, A.X, d, d, A.Extended (16, A.SXTW, 0))))
        end
    | _ =>
        (* the opposite condition, a bit of the word (b.cond: bit 0; cbz, tbz: bit 24), over a branch *)
        let
          val opposite = Word32.xorb (word, if Word32.andb (word, 0wxFF000000) = 0wx54000000 then 0w1 else 0wx01000000)
          val zero = IntInf.fromInt 0
        in
          put (out, at, A.relocate (kind, opposite, zero, IntInf.fromInt 8));
          put (out, at + 4, #1 (A.encode (A.B (A.Int (t - (at + 4))))))
        end

  fun finish ({code, len, references, fixups, labels, nlabels, ...} : t) : result =
    let
      val labels = !labels and nl = !nlabels
      val total = !len
      fun bound l = Array.sub (labels, l) >= 0
      (* the references in order, but those to a label never bound and those
         of data that a linker is to fill *)
      fun local' ({kind, label, ...} : reference) = bound label andalso kind <> A.ABS64 andalso kind <> A.ABS32 andalso kind <> A.PREL64
      val (mine, others) = List.partition local' (List.rev (!references))
      val slack = List.foldl (fn ({kind, ...}, n) => n + growth kind) 0 mine
      fun anyShort [] = false
        | anyShort ({kind, ...} :: rest) = total + slack > reach kind orelse anyShort rest
      fun number n = IntInf.fromInt n
      fun kept at =
        List.map (fn {offset, kind, referent, addend} => {offset = at offset, kind = kind, referent = referent, addend = addend})
                 (List.rev (!fixups)
                  @ List.map (fn {pos, kind, label, add, ...} => {offset = pos, kind = kind, referent = A.ToLabel label, addend = add}) others)
      fun sorted fs =
        case others of
          [] => fs
        | _ => let fun insert (f : A.fixup, []) = [f]
                     | insert (f, g :: gs) = if #offset f <= #offset g then f :: g :: gs else g :: insert (f, gs)
               in List.foldr insert [] fs end
    in
      if not (anyShort mine) then
        let val a = !code
        in
          List.app (fn {pos, kind, word, label, add} =>
                      put (a, pos, A.relocate (kind, word, number pos, number (Array.sub (labels, label) + add)))) mine;
          {code = Word8ArraySlice.vector (Word8ArraySlice.slice (a, 0, SOME total)), fixups = sorted (kept (fn p => p)),
           labelOffset = fn l => if l >= 0 andalso l < nl andalso bound l then SOME (Array.sub (labels, l)) else NONE,
           grown = 0, passes = 0}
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
            else let val m = (lo + hi) div 2 in if #pos (Vector.sub (refs, m)) < p then index (p, m + 1, hi) else index (p, lo, m) end
          fun moved p = p + Array.sub (before', index (p, 0, n))
          val labelRef = Array.tabulate (nl, fn l => if bound l then index (Array.sub (labels, l), 0, n) else 0)
          fun labelAt l = Array.sub (labels, l) + Array.sub (before', Array.sub (labelRef, l))
          val passes = ref 0
          fun pass () =
            let
              val changed = ref false
              fun sum (i, c) =
                (Array.update (before', i, c);
                 if i < n then sum (i + 1, if Array.sub (grew, i) then c + growth (#kind (Vector.sub (refs, i))) else c) else ())
              val () = sum (0, 0)
              val () =
                Vector.appi (fn (i, {pos, kind, label, add, ...} : reference) =>
                               if Array.sub (grew, i) then ()
                               else if Int.abs (labelAt label + add - (pos + Array.sub (before', i))) > reach kind
                               then (Array.update (grew, i, true); changed := true) else ()) refs
            in passes := !passes + 1; !changed end
          fun loop () = if pass () then loop () else ()
          val () = loop ()
          val out = Word8Array.array (total + Array.sub (before', n), 0w0)
          val a = !code
          fun copy (from, to, at) =
            if to > from then Word8ArraySlice.copy {src = Word8ArraySlice.slice (a, from, SOME (to - from)), dst = out, di = at} else ()
          val last =
            Vector.foldli (fn (i, r as {pos, kind, word, label, add} : reference, from) =>
                             let val at = pos + Array.sub (before', i) val t = labelAt label + add
                             in
                               copy (from, pos, from + Array.sub (before', i));
                               if Array.sub (grew, i) then long (out, at, r, t)
                               else put (out, at, A.relocate (kind, word, number at, number t));
                               pos + 4
                             end) 0 refs
        in
          copy (last, total, last + Array.sub (before', n));
          {code = Word8Array.vector out, fixups = sorted (kept moved),
           labelOffset = fn l => if l >= 0 andalso l < nl andalso bound l then SOME (labelAt l) else NONE,
           grown = Array.foldl (fn (g, k) => if g then k + 1 else k) 0 grew, passes = !passes}
        end
    end
end
