(* The code buffer (x64_buffer_sig.sml): bytes in an array that doubles
   when it fills (X64.encodeInto writes into it), and beside them
   the places whose size waits for the layout, the jumps to labels and the
   alignments. `finish` sizes them in GNU as's relax_segment order (each
   jump short at first, unless its label is elsewhere, and only growing), then
   copies the bytes out with the jumps and fills put in, and patches the
   fixups it can. Offsets within one buffer are ints. What a buffer holds is
   in arrays of numbers that it keeps when it is cleared, so that the code of
   many functions is made in the arrays of the largest.

   Implements: X64_BUFFER *)
structure X64Buffer :> X64_BUFFER =
struct
  datatype fill = Nops | Zeros
  type fixup = {offset : int, kind : X64.fixkind, referent : X64.referent, addend : IntInf.int, branch : bool}
  type result = {code : Word8Vector.vector, fixups : fixup list, labelOffset : X64.label -> int option,
                 align : int, short : int, long : int, passes : int}

  (* A fixup by its buffer offset and the number of places before it. *)
  type pending = {pos : int, k : int, kind : X64.fixkind, referent : X64.referent, addend : IntInf.int,
                  branch : bool}

  type t = {code : Word8Array.array ref, len : int ref,
            (* The places in the code whose size waits, each at a buffer
               offset (vpos), before whose byte its own go: of a jump its
               condition's code, ~1 for jmp (vcond), its label (vlabel) and
               what is added to that (vadd, of no elements while every one
               is 0); of an alignment how it fills (nops, nopsAfterData or
               zeroFill, each below ~1) and what it is a multiple of *)
            vpos : int array ref, vcond : int array ref, vlabel : int array ref, vadd : IntInf.int array ref, nvars : int ref,
            fixups : pending list ref, fx : X64.fixup list ref,
            (* per label: the buffer offset (~1 unbound), the places before it, external *)
            lpos : int array ref, lk : int array ref, lext : bool array ref, nlabels : int ref,
            lastData : bool ref, maxAlign : int ref,
            (* what finish works in: the places' sizes, the sizes of those
               before each, now and at the pass before, and the alignments *)
            sizes : int array ref, cum : int array ref, old : int array ref, aligns : int array ref}

  val nops = ~2
  val nopsAfterData = ~3
  val zeroFill = ~4

  fun bad s = raise X64.Encode s

  val zero = IntInf.fromInt 0
  val four = IntInf.fromInt 4
  val minAim = IntInf.fromInt ~127
  val maxAim = IntInf.fromInt 128
  fun pow2Inf k = IntInf.pow (IntInf.fromInt 2, k)
  val minS8 = IntInf.fromInt ~128
  val two8 = IntInf.fromInt 256
  val minS16 = IntInf.~ (pow2Inf 15)
  val two16 = IntInf.fromInt 65536
  val minS32 = IntInf.~ (pow2Inf 31)
  val two32 = pow2Inf 32
  val minS64 = IntInf.~ (pow2Inf 63)
  val two64 = pow2Inf 64

  fun numbers n = ref (Array.array (n, 0))
  fun new () : t =
    {code = ref (Word8Array.array (4096, 0w0)), len = ref 0,
     vpos = numbers 64, vcond = numbers 64, vlabel = numbers 64, vadd = ref (Array.fromList []), nvars = ref 0,
     fixups = ref [], fx = ref [],
     lpos = numbers 64, lk = numbers 64, lext = ref (Array.array (64, false)),
     nlabels = ref 0, lastData = ref false, maxAlign = ref 1,
     sizes = numbers 64, cum = numbers 64, old = numbers 64, aligns = numbers 64}

  fun clear ({len, vadd, nvars, fixups, fx, nlabels, lastData, maxAlign, ...} : t) =
    (len := 0; nvars := 0; fixups := []; fx := []; nlabels := 0; lastData := false; maxAlign := 1;
     if Array.length (!vadd) = 0 then () else vadd := Array.fromList [])

  fun grow (r, n, init) =
    let val a = !r
    in
      if n < Array.length a then ()
      else if n >= Array.maxLen then bad "too many labels"
      else
        let
          val len = Array.length a
          val cap = if len > Array.maxLen div 2 then Array.maxLen else 2 * len
          val a' = Array.array (cap, init)
        in Array.copy {src = a, dst = a', di = 0}; r := a' end
    end

  (* room for n more bytes *)
  fun room ({code, len, ...} : t, n) =
    let
      val a = !code
      val cur = !len
      val cap = Word8Array.maxLen
    in
      if n > cap - cur then bad "code buffer size limit exceeded"
      else
        let val need = cur + n
        in
          if need <= Word8Array.length a then ()
          else
            let
              fun size c =
                if c >= need then c
                else if c > cap div 2 then cap
                else size (2 * c)
              val a' = Word8Array.array (size (Word8Array.length a), 0w0)
            in Word8ArraySlice.copy {src = Word8ArraySlice.slice (a, 0, SOME cur), dst = a', di = 0}; code := a' end
        end
    end

  fun newLabel ({lpos, lk, lext, nlabels, ...} : t) =
    let val n = !nlabels
    in
      if n < Array.length (!lpos) then () else (grow (lpos, n, 0); grow (lk, n, 0); grow (lext, n, false));
      Array.update (!lpos, n, ~1); Array.update (!lext, n, false);
      nlabels := n + 1; n
    end

  (* a place whose size waits, at the buffer's end *)
  fun waiting ({len, vpos, vcond, vlabel, vadd, nvars, ...} : t, cond, label, add) =
    let val n = !nvars
    in
      if n < Array.length (!vpos) then () else (grow (vpos, n, 0); grow (vcond, n, 0); grow (vlabel, n, 0));
      Array.update (!vpos, n, !len); Array.update (!vcond, n, cond); Array.update (!vlabel, n, label);
      if add = zero andalso Array.length (!vadd) = 0 then ()
      else
        (if Array.length (!vadd) = 0 then vadd := Array.array (Array.length (!vpos), zero) else grow (vadd, n, zero);
         Array.update (!vadd, n, add));
      nvars := n + 1
    end

  fun checkLabel ({nlabels, ...} : t, l) =
    if l < 0 orelse l >= !nlabels then bad ("label " ^ Int.toString l ^ " is not of this buffer") else ()

  fun bind (b as {len, lpos, lk, nvars, ...} : t, l) =
    (checkLabel (b, l);
     if Array.sub (!lpos, l) >= 0 then bad ("label " ^ Int.toString l ^ " is bound twice") else ();
     Array.update (!lpos, l, !len);
     Array.update (!lk, l, !nvars))

  fun here b = let val l = newLabel b in bind (b, l); l end

  fun external (b as {lext, ...} : t, l) = (checkLabel (b, l); Array.update (!lext, l, true))

  fun isBranch i =
    case i of
      X64.Call (X64.Near _) => true
    | X64.Jmp (X64.Near _) => true
    | X64.Jmp (X64.Short _) => true
    | X64.Jcc (_, X64.Near _) => true
    | X64.Jcc (_, X64.Short _) => true
    | _ => false

  (* fs the last first, as X64.encodeInto leaves them; !fixups stays the last first *)
  fun record ({fixups, nvars, ...} : t, fs, branch) =
    let val k = !nvars
    in
      List.foldr (fn ({offset, kind, referent, addend}, ()) =>
                    fixups := {pos = offset, k = k, kind = kind, referent = referent, addend = addend,
                               branch = branch} :: !fixups) () fs
    end

  fun encode (b as {code, len, fx, lastData, ...} : t, i) =
    (room (b, X64.maxLength);
     fx := [];
     let
       val endPos = X64.encodeInto (!code, !len, fx, i)
       val fs = !fx
     in
       List.app (fn {referent = X64.ToLabel l, ...} => checkLabel (b, l) | _ => ()) fs;
       len := endPos;
       case fs of
         [] => ()
       | _ => record (b, fs, isBranch i);
       lastData := false
     end)

  (* ---- the commonest instructions, from numbers: no X64.instr is made,
     nor a number of any size ---- *)
  fun byte (a, p, n) = Word8Array.update (a, p, Word8.fromInt n)
  (* (div floors, so that a negative number gives its two's complement) *)
  fun byte4 (a, p, n) =
    (byte (a, p, n); byte (a, p + 1, n div 0x100); byte (a, p + 2, n div 0x10000); byte (a, p + 3, n div 0x1000000))
  fun reg r = if r >= 0 andalso r < 16 then () else bad "register out of range"
  fun hi r = if r >= 8 then 1 else 0
  fun lo r = if r >= 8 then r - 8 else r
  fun fits8 k = k >= ~128 andalso k < 128
  (* n where 32 bits hold it -- that the machine extends by its sign, or,
     where w is 0, that it takes as they are -- asked of its upper half, for
     2 to the 31 may be no int *)
  fun in32 (w, n) =
    let val h = n div 0x10000
    in if h >= ~0x8000 andalso h < (if w = 0 then 0x10000 else 0x8000) then n else bad "a number past 32 bits" end
  fun in8 n = if n >= ~128 andalso n < 256 then n else bad "a number past 8 bits"
  (* where the instruction begins, with room for it *)
  fun start (b as {code, len, lastData, ...} : t) =
    let val p = !len
    in
      if Word8Array.length (!code) - p >= X64.maxLength then () else room (b, X64.maxLength);
      lastData := false; p
    end
  fun opcode (a, p, opc) =
    if opc < 0x100 then (byte (a, p, opc); p + 1) else (byte (a, p, opc div 0x100); byte (a, p + 1, opc); p + 2)
  fun rr (b as {code, len, ...} : t, opc, r, m) =
    let val p = start b val a = !code
    in
      reg r; reg m;
      byte (a, p, 0x48 + 4 * hi r + hi m); byte (a, p + 1, opc); byte (a, p + 2, 0xC0 + 8 * lo r + lo m);
      len := p + 3
    end
  (* REX, opcode, ModRM, SIB and displacement at p: where they end *)
  fun memory (a, p, w, opc, r, base, k) =
    let
      val () = (reg r; reg base)
      val rex = w + 4 * hi r + hi base
      val p = if rex = 0 then p else (byte (a, p, 0x40 + rex); p + 1)
      val p = opcode (a, p, opc)
      val m = lo base
      val md = if k = 0 andalso m <> 5 then 0 else if fits8 k then 0x40 else 0x80
      val () = byte (a, p, md + 8 * lo r + m)
      val p = if m = 4 then (byte (a, p + 1, 0x24); p + 2) else p + 1
    in if md = 0 then p else if md = 0x40 then (byte (a, p, k); p + 1) else (byte4 (a, p, in32 (8, k)); p + 4) end
  fun rm (b as {code, len, ...} : t, w, opc, r, base, k) =
    let val p = start b in len := memory (!code, p, w, opc, r, base, k) end
  fun mi8 (b as {code, len, ...} : t, w, opc, ext, base, k, n) =
    let val p = start b val a = !code val p = memory (a, p, w, opc, ext, base, k) in byte (a, p, in8 n); len := p + 1 end
  fun mi32 (b as {code, len, ...} : t, w, opc, ext, base, k, n) =
    let val p = start b val a = !code val p = memory (a, p, w, opc, ext, base, k) in byte4 (a, p, in32 (w, n)); len := p + 4 end
  fun ri (b as {code, len, ...} : t, n, r, k) =
    let val p = start b val a = !code
    in
      reg r;
      byte (a, p, 0x48 + hi r);
      if fits8 k then (byte (a, p + 1, 0x83); byte (a, p + 2, 0xC0 + 8 * n + lo r); byte (a, p + 3, k); len := p + 4)
      else if r = 0 then (byte (a, p + 1, 8 * n + 5); byte4 (a, p + 2, in32 (8, k)); len := p + 6)
      else (byte (a, p + 1, 0x81); byte (a, p + 2, 0xC0 + 8 * n + lo r); byte4 (a, p + 3, in32 (8, k)); len := p + 7)
    end
  fun shift (b as {code, len, ...} : t, n, r, k) =
    let val p = start b val a = !code
    in
      reg r;
      byte (a, p, 0x48 + hi r); byte (a, p + 1, if k = 1 then 0xD1 else 0xC1); byte (a, p + 2, 0xC0 + 8 * n + lo r);
      if k = 1 then len := p + 3 else (byte (a, p + 3, if k < 0 then bad "a shift by a negative number" else in8 k); len := p + 4)
    end
  fun movi (b as {code, len, ...} : t, r, n) =
    let val p = start b val a = !code
        val () = reg r
        val p = if r >= 8 then (byte (a, p, 0x41); p + 1) else p
    in byte (a, p, 0xB8 + lo r); byte4 (a, p + 1, in32 (0, n)); len := p + 5 end
  (* an instruction's last field, of 32 bits at p, that a fixup relative to it fills *)
  val less4 = IntInf.fromInt ~4
  fun refer ({code, len, fixups, nvars, ...} : t, p, kind, referent, branch) =
    (byte4 (!code, p, 0);
     fixups := {pos = p, k = !nvars, kind = kind, referent = referent, addend = less4, branch = branch} :: !fixups;
     len := p + 4)
  fun rip (b as {code, ...} : t, w, opc, r, referent) =
    let
      val p = start b val a = !code
      val () = (reg r; case referent of X64.ToLabel l => checkLabel (b, l) | X64.ToSymbol _ => ())
      val rex = w + 4 * hi r
      val p = if rex = 0 then p else (byte (a, p, 0x40 + rex); p + 1)
      val p = opcode (a, p, opc)
    in byte (a, p, 8 * lo r + 5); refer (b, p + 1, X64.PC32, referent, false) end
  fun near (b as {code, ...} : t, opc, sym) =
    let val p = start b in byte (!code, p, opc); refer (b, p + 1, X64.PLT32, X64.ToSymbol sym, true) end
  fun branch (b as {lastData, ...} : t, c, l) = (checkLabel (b, l); waiting (b, c, l, zero); lastData := false)

  fun emit (b, i) =
    case i of
      X64.Mov (X64.Q, X64.R s, X64.R d) => rr (b, 0x89, s, d)
    | X64.Call (X64.Near (X64.Sym {sym, add, md = X64.Plain})) => if add = zero then near (b, 0xE8, sym) else encode (b, i)
    | X64.Jmp (X64.Near (X64.Sym {sym, add, md = X64.Plain})) => if add = zero then near (b, 0xE9, sym) else encode (b, i)
    | X64.Call (X64.Ind (X64.M (X64.Rip (X64.Sym {sym, add, md = X64.Plain})))) =>
        if add = zero then rip (b, 0, 0xFF, 2, X64.ToSymbol sym) else encode (b, i)
    | _ => encode (b, i)

  fun jump (b as {lastData, ...} : t, c, v) =
    case v of
      X64.Lab {label, add} =>
        (checkLabel (b, label);
         waiting (b, case c of NONE => ~1 | SOME c => X64.condCode c, label, add);
         lastData := false)
    | _ => emit (b, case c of NONE => X64.Jmp (X64.Near v) | SOME c => X64.Jcc (c, X64.Near v))

  fun bytes (b as {code, len, lastData, ...} : t, v) =
    let val n = Word8Vector.length v
    in
      if n = 0 then ()
      else
        (room (b, n);
         Word8Array.copyVec {src = v, dst = !code, di = !len};
         len := !len + n;
         lastData := true)
    end

  (* zeros written, for an exception in X64.encodeInto may have left bytes past the end *)
  fun fill (a, from, to) = if from >= to then () else (Word8Array.update (a, from, 0w0); fill (a, from + 1, to))
  fun zeros (b as {code, len, lastData, ...} : t, n) =
    if n < 0 then bad "a negative count of zeros"
    else if n = 0 then ()
    else (room (b, n); fill (!code, !len, !len + n); len := !len + n; lastData := true)

  fun le (a, p, v, n) =
    if n <= 0 then ()
    else
      let val r = IntInf.toInt (IntInf.mod (v, two16))
      in
        Word8Array.update (a, p, Word8.fromInt r);
        if n >= 2 then Word8Array.update (a, p + 1, Word8.fromInt (r div 256)) else ();
        le (a, p + 2, IntInf.div (v, two16), n - 2)
      end

  fun fitsData (n, k) =
    case n of
      1 => IntInf.>= (k, minS8) andalso IntInf.< (k, two8)
    | 2 => IntInf.>= (k, minS16) andalso IntInf.< (k, two16)
    | 4 => IntInf.>= (k, minS32) andalso IntInf.< (k, two32)
    | 8 => IntInf.>= (k, minS64) andalso IntInf.< (k, two64)
    | _ => false

  fun data (b as {code, len, lastData, ...} : t, n, v) =
    let
      val kind = case n of 1 => X64.ABS8 | 2 => X64.ABS16 | 4 => X64.ABS32 | 8 => X64.ABS64
                         | _ => bad "a datum of 1, 2, 4 or 8 bytes"
      val off = !len
    in
      (case v of
         X64.Int k =>
           (if fitsData (n, k) then () else bad "datum out of range";
            room (b, n); le (!code, off, k, n); len := off + n)
       | X64.Sym {sym, add, md} =>
           (case md of
              X64.Plain => ()
            | _ => bad "a relocation modifier is not allowed in data";
            zeros (b, n);
            record (b, [{offset = off, kind = kind, referent = X64.ToSymbol sym, addend = add}], false))
       | X64.Lab {label, add} =>
           (checkLabel (b, label);
            zeros (b, n);
            record (b, [{offset = off, kind = kind, referent = X64.ToLabel label, addend = add}], false)));
      lastData := true
    end

  fun isPow2 m =
    if m = 1 then true
    else if m mod 2 <> 0 then false
    else isPow2 (m div 2)

  fun align (b as {lastData, maxAlign, ...} : t, n, f) =
    (if n < 1 orelse not (isPow2 n) then bad ("an alignment of " ^ Int.toString n ^ ", not a power of two") else ();
     if n <= 1 then ()
     else
       (if n > !maxAlign then maxAlign := n else ();
        waiting (b, case f of Zeros => zeroFill | Nops => if !lastData then nopsAfterData else nops, n, zero)))

  (* GNU as's NOPs for x86-64, one to eleven bytes *)
  val nopPatterns =
    Vector.fromList
      (List.map (Word8Vector.fromList o List.map Word8.fromInt)
        [[0x90], [0x66, 0x90], [0x0f, 0x1f, 0x00], [0x0f, 0x1f, 0x40, 0x00], [0x0f, 0x1f, 0x44, 0x00, 0x00],
         [0x66, 0x0f, 0x1f, 0x44, 0x00, 0x00], [0x0f, 0x1f, 0x80, 0x00, 0x00, 0x00, 0x00],
         [0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00], [0x66, 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00],
         [0x66, 0x2e, 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00],
         [0x66, 0x66, 0x2e, 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00]])

  fun pcKind k = case k of X64.PC32 => true | X64.PLT32 => true | X64.PC8 => true | _ => false

  (* two lists sorted by offset, merged *)
  fun merge (xs : fixup list, ys : fixup list) =
    let
      fun go ([], ys, acc) = List.revAppend (acc, ys)
        | go (xs, [], acc) = List.revAppend (acc, xs)
        | go (xs as (x : fixup) :: xr, ys as (y : fixup) :: yr, acc) =
            if #offset x <= #offset y then go (xr, ys, x :: acc)
            else go (xs, yr, y :: acc)
    in go (xs, ys, []) end

  fun finish ({code, len, vpos, vcond, vlabel, vadd, nvars, fixups, lpos, lk, lext, nlabels, maxAlign, sizes, cum, old, aligns, ...} : t,
              resolve) =
    let
      val n = !nvars
      val vpos = !vpos and vcond = !vcond and vlabel = !vlabel and vadd = !vadd
      val added = Array.length vadd > 0
      fun addOf i = if added then Array.sub (vadd, i) else zero
      val lpos = !lpos and lk = !lk and lext = !lext
      val nl = !nlabels
      fun inBuffer l = l >= 0 andalso l < nl andalso Array.sub (lpos, l) >= 0 andalso not (Array.sub (lext, l))
      fun fit r = if Array.length (!r) > n then () else r := Array.array (Int.max (n + 1, 2 * Array.length (!r)), 0)
      val () = (fit sizes; fit cum; fit old; fit aligns)
      val sizes = !sizes and aligns = !aligns   (* aligns: how many alignments are before each *)
      val maxLen = Word8Array.maxLen
      val blen = !len
      (* the sizes of the places so far, c, and one more's: with the buffer's
         bytes never past maxLen, so that no sum of an offset and the sizes
         before it is *)
      val most = maxLen - blen
      fun plus (c, sz) = if sz > most - c then bad "code buffer size limit exceeded" else c + sz
      fun pad (addr, m) =
        let val r = addr mod m
        in if r = 0 then 0 else m - r end
      fun longSize c = if c < 0 then 5 else 6
      (* at first, a jump to a label of this buffer is short, any other long *)
      val () =
        let
          val cum = !cum
          fun go (i, c, k) =
            (Array.update (cum, i, c); Array.update (aligns, i, k);
             if i >= n then ()
             else
               let
                 val cond = Array.sub (vcond, i) val l = Array.sub (vlabel, i)
                 val sz = if cond < ~1 then pad (Array.sub (vpos, i) + c, l) else if inBuffer l then 2 else longSize cond
               in Array.update (sizes, i, sz); go (i + 1, plus (c, sz), if cond < ~1 then k + 1 else k) end)
        in go (0, 0, 0) end
      val passes = ref 0
      (* GNU as's relax_segment: in order, a forward target moved by the
         stretch so far unless an alignment lies between *)
      fun pass () =
        let
          val earlier = !cum val now = !old
          val () = (cum := now; old := earlier)
          fun size (i, c, cond) =
            let
              val label = Array.sub (vlabel, i)
              val address = Array.sub (vpos, i) + c + 1
              val stretch = c - Array.sub (earlier, i)
              val lp = Array.sub (lpos, label) val k = Array.sub (lk, label)
              (* whether the alignments between leave a label ahead where it was *)
              fun still () = stretch > 0 andalso Array.sub (aligns, k) <> Array.sub (aligns, i + 1)
              fun reach t = let val aim = t - address in if aim > 128 orelse aim < ~127 then longSize cond else 2 end
              fun reachInf t =
                let val aim = IntInf.- (t, IntInf.fromInt address)
                in if IntInf.> (aim, maxAim) orelse IntInf.< (aim, minAim) then longSize cond else 2 end
            in
              if addOf i = zero then
                if k <= i then reach (lp + Array.sub (now, k))
                else
                  let val ot = lp + Array.sub (earlier, k)
                  in
                    if stretch = 0 then reach ot
                    else if still () then if ot < address then 2 else reach ot
                    else if stretch > maxLen - ot then bad "code buffer size limit exceeded"
                    else reach (ot + stretch)
                  end
              else if k <= i then reachInf (IntInf.+ (IntInf.fromInt (lp + Array.sub (now, k)), addOf i))
              else
                let val ot = IntInf.+ (IntInf.fromInt (lp + Array.sub (earlier, k)), addOf i)
                in
                  if still () then if IntInf.< (ot, IntInf.fromInt address) then 2 else reachInf ot
                  else reachInf (IntInf.+ (ot, IntInf.fromInt stretch))
                end
            end
          fun go (i, c, changed) =
            (Array.update (now, i, c);
             if i >= n then changed
             else
               let val cond = Array.sub (vcond, i) val sz = Array.sub (sizes, i)
               in
                 if cond >= ~1 andalso sz <> 2 then go (i + 1, plus (c, sz), changed)
                 else
                   let val sz' = if cond < ~1 then pad (Array.sub (vpos, i) + c, Array.sub (vlabel, i)) else size (i, c, cond)
                   in
                     if sz' = sz then go (i + 1, plus (c, sz), changed)
                     else (Array.update (sizes, i, sz'); go (i + 1, plus (c, sz'), true))
                   end
               end)
        in passes := !passes + 1; go (0, 0, false) end
      fun loop () = if pass () then loop () else ()
      val () = loop ()
      val cum = !cum

      fun addrOf (pos, k) = pos + Array.sub (cum, k)
      fun labelAddr l = addrOf (Array.sub (lpos, l), Array.sub (lk, l))
      val code = !code
      val out = Word8Array.array (blen + Array.sub (cum, n), 0w0)
      fun copy (from, to, at) =
        if to - from > 8 then Word8ArraySlice.copy {src = Word8ArraySlice.slice (code, from, SOME (to - from)), dst = out, di = at}
        else
          let fun go (i, j) = if i >= to then () else (Word8Array.update (out, j, Word8Array.sub (code, i)); go (i + 1, j + 1))
          in go (from, at) end
      fun putByte (at, x) = Word8Array.update (out, at, Word8.fromInt x)
      fun patchInf (at, x, count) =
        if count <= 0 then ()
        else
          let val r = IntInf.toInt (IntInf.mod (x, two8))
          in putByte (at, r); patchInf (at + 1, IntInf.div (x, two8), count - 1) end
      fun putVec (at, v) = Word8Vector.appi (fn (j, w) => Word8Array.update (out, at + j, w)) v
      fun putNops (at, count) =
        if count <= 0 then ()
        else if count >= 11 then (putVec (at, Vector.sub (nopPatterns, 10)); putNops (at + 11, count - 11))
        else putVec (at, Vector.sub (nopPatterns, count - 1))
      val nshort = ref 0
      val nlong = ref 0
      val longFixups = ref []
      fun place (i, prev) =
        if i >= n then copy (prev, blen, prev + Array.sub (cum, n))
        else
          let
            val pos = Array.sub (vpos, i) val c = Array.sub (cum, i)
            val at = pos + c
            val () = copy (prev, pos, prev + c)
            val sz = Array.sub (sizes, i) val cond = Array.sub (vcond, i)
          in
            (if cond < ~1 then
               if cond = zeroFill orelse sz = 0 then ()
               else if cond = nopsAfterData then (putByte (at, 0x90); putNops (at + 1, sz - 1))
               else putNops (at, sz)
             else
               let val label = Array.sub (vlabel, i) val add = addOf i
               in
                 if sz = 2 then
                   (nshort := !nshort + 1;
                    putByte (at, if cond < 0 then 0xEB else 0x70 + cond);
                    putByte (at + 1, if add = zero then labelAddr label - (at + 2)
                                     else IntInf.toInt (IntInf.+ (IntInf.fromInt (labelAddr label - (at + 2)), add))))
                 else
                   let
                     val opAt = if cond < 0 then (putByte (at, 0xE9); at + 1)
                                else (putByte (at, 0x0F); putByte (at + 1, 0x80 + cond); at + 2)
                   in
                     nlong := !nlong + 1;
                     if inBuffer label then
                       let val d = labelAddr label - (at + sz)
                       in
                         if add = zero andalso d >= ~1073741824 andalso d < 1073741823 then byte4 (out, opAt, d)
                         else
                           let val d = IntInf.+ (IntInf.fromInt d, add)
                           in
                             if X64.fitsS32 d then () else bad ("a jump to label " ^ Int.toString label ^ " does not reach");
                             patchInf (opAt, d, 4)
                           end
                       end
                     else longFixups := {offset = at + sz - 4, kind = X64.PLT32, referent = X64.ToLabel label,
                                         addend = IntInf.- (add, four), branch = true} :: !longFixups
                   end
               end);
            place (i + 1, pos)
          end
      val () = place (0, 0)

      (* the fixups: patched when resolvable, else kept *)
      fun patch ({pos, k, kind, referent, addend, branch} : pending, kept) =
        let
          val at = addrOf (pos, k)
          val f = {offset = at, kind = kind, referent = referent, addend = addend, branch = branch}
        in
          case referent of
            X64.ToLabel l =>
              if pcKind kind andalso inBuffer l andalso resolve f then
                let val d = IntInf.+ (IntInf.fromInt (labelAddr l - at), addend)
                in
                  if kind = X64.PC8 then
                    (if X64.fitsS8 d then () else bad ("a short jump to label " ^ Int.toString l ^ " does not reach");
                     patchInf (at, d, 1))
                  else
                    (if X64.fitsS32 d then () else bad ("a reference to label " ^ Int.toString l ^ " does not reach");
                     patchInf (at, d, 4));
                  kept
                end
              else f :: kept
          | X64.ToSymbol _ => f :: kept
        end
      (* !fixups is the newest first, so the fold leaves the kept ones by offset *)
      val kept = List.foldl patch [] (!fixups)
      val offsets = Vector.tabulate (nl, fn l => if Array.sub (lpos, l) >= 0 then labelAddr l else ~1)
    in
      {code = Word8Array.vector out,
       fixups = merge (kept, List.rev (!longFixups)),
       labelOffset = fn l =>
         if l >= 0 andalso l < nl then
           let val off = Vector.sub (offsets, l) in if off < 0 then NONE else SOME off end
         else NONE,
       align = !maxAlign, short = !nshort, long = !nlong, passes = !passes}
    end
end
