(* The code buffer (x64_buffer_sig.sml): bytes in an array that doubles
   when it fills (X64.encodeInto writes into it), and beside them
   the places whose size waits for the layout, the jumps to labels and the
   alignments. `finish` sizes them in GNU as's relax_segment order (each
   jump short at first, unless its label is elsewhere, and only growing), then
   copies the bytes out with the jumps and fills put in, and patches the
   fixups it can. Offsets within one buffer are ints.

   Implements: X64_BUFFER *)
structure X64Buffer :> X64_BUFFER =
struct
  datatype fill = Nops | Zeros
  type fixup = {offset : int, kind : X64.fixkind, referent : X64.referent, addend : IntInf.int, branch : bool}
  type result = {code : Word8Vector.vector, fixups : fixup list, labelOffset : X64.label -> int option,
                 align : int, short : int, long : int, passes : int}

  (* A place in the code: a jump (cond ~1 for jmp) or an alignment, at a
     buffer offset; its bytes go in before the byte there. *)
  datatype var = Branch of {pos : int, cond : int, label : int, add : IntInf.int}
               | Align of {pos : int, align : int, nops : bool, afterData : bool}

  (* A fixup by its buffer offset and the number of places before it. *)
  type pending = {pos : int, k : int, kind : X64.fixkind, referent : X64.referent, addend : IntInf.int,
                  branch : bool}

  type t = {code : Word8Array.array ref, len : int ref,
            vars : var list ref, nvars : int ref,
            fixups : pending list ref, fx : X64.fixup list ref,
            (* per label: the buffer offset (~1 unbound), the places before it, external *)
            lpos : int array ref, lk : int array ref, lext : bool array ref, nlabels : int ref,
            lastData : bool ref, maxAlign : int ref}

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

  fun new () : t =
    {code = ref (Word8Array.array (4096, 0w0)), len = ref 0, vars = ref [], nvars = ref 0, fixups = ref [], fx = ref [],
     lpos = ref (Array.array (64, ~1)), lk = ref (Array.array (64, 0)), lext = ref (Array.array (64, false)),
     nlabels = ref 0, lastData = ref false, maxAlign = ref 1}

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
    in grow (lpos, n, ~1); grow (lk, n, 0); grow (lext, n, false); nlabels := n + 1; n end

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

  fun emit (b as {code, len, fx, lastData, ...} : t, i) =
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

  fun jump (b as {len, vars, nvars, lastData, ...} : t, c, v) =
    case v of
      X64.Lab {label, add} =>
        (checkLabel (b, label);
         vars := Branch {pos = !len, cond = (case c of NONE => ~1 | SOME c => X64.condCode c),
                         label = label, add = add} :: !vars;
         nvars := !nvars + 1;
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

  fun align ({len, vars, nvars, lastData, maxAlign, ...} : t, n, f) =
    (if n < 1 orelse not (isPow2 n) then bad ("an alignment of " ^ Int.toString n ^ ", not a power of two") else ();
     if n <= 1 then ()
     else
       (if n > !maxAlign then maxAlign := n else ();
        vars := Align {pos = !len, align = n, nops = (f = Nops), afterData = !lastData} :: !vars;
        nvars := !nvars + 1))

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

  fun finish ({code, len, vars, fixups, lpos, lk, lext, nlabels, maxAlign, ...} : t, resolve) =
    let
      val vars = Vector.fromList (List.rev (!vars))
      val n = Vector.length vars
      val lpos = !lpos and lk = !lk and lext = !lext
      val nl = !nlabels
      fun inBuffer l = l >= 0 andalso l < nl andalso Array.sub (lpos, l) >= 0 andalso not (Array.sub (lext, l))
      val sizes = Array.array (n, 0)
      val cum = Array.array (n + 1, 0)       (* the sizes of the places before i *)
      val aligns = Array.array (n + 1, 0)    (* the alignments before i *)
      val () = Vector.appi (fn (i, v) =>
                              Array.update (aligns, i + 1,
                                            Array.sub (aligns, i) + (case v of Align _ => 1 | _ => 0))) vars
      val maxLen = Word8Array.maxLen
      val blen = !len
      fun checkedAdd (x, y) = if y > maxLen - x then bad "code buffer size limit exceeded" else x + y
      fun pad (addr, m) =
        let val r = addr mod m
        in if r = 0 then 0 else m - r end
      fun posOf v = case v of Branch {pos, ...} => pos | Align {pos, ...} => pos
      fun longSize c = if c < 0 then 5 else 6
      (* at first, a jump to a label of this buffer is short, any other long *)
      val _ =
        Vector.foldli
          (fn (i, v, c) =>
             let
               val sz = case v of
                          Branch {label, cond, ...} => if inBuffer label then 2 else longSize cond
                        | Align {pos, align = m, ...} => pad (checkedAdd (pos, c), m)
               val c' = checkedAdd (c, sz)
             in Array.update (sizes, i, sz); Array.update (cum, i + 1, c'); c' end)
          0 vars
      val _ = checkedAdd (blen, Array.sub (cum, n))
      val passes = ref 0
      (* GNU as's relax_segment: in order, a forward target moved by the
         stretch so far unless an alignment lies between *)
      fun pass () =
        let
          val old = Array.tabulate (n + 1, fn i => Array.sub (cum, i))
          val changed = ref false
          fun go (i, c) =
            if i >= n then (ignore (checkedAdd (blen, c)); Array.update (cum, n, c))
            else
              let
                val () = Array.update (cum, i, c)
                val v = Vector.sub (vars, i)
                val a = checkedAdd (posOf v, c)
                val stretch = c - Array.sub (old, i)
                val sz = Array.sub (sizes, i)
                val sz' =
                  case v of
                    Align {align = m, ...} => pad (a, m)
                  | Branch {label, add, cond, ...} =>
                      if sz <> 2 then sz
                      else
                        let
                          val lp = Array.sub (lpos, label) and k = Array.sub (lk, label)
                          val address = checkedAdd (a, 1)
                        in
                          if add = zero then
                            let
                              val target =
                                if k <= i then SOME (lp + Array.sub (cum, k))
                                else
                                  let val ot = lp + Array.sub (old, k)
                                  in
                                    if stretch = 0 then SOME ot
                                    else if stretch < 0 orelse Array.sub (aligns, k) = Array.sub (aligns, i + 1)
                                    then SOME (if stretch > maxLen - ot then bad "code buffer size limit exceeded"
                                               else ot + stretch)
                                    else if ot < address then NONE
                                    else SOME ot
                                  end
                            in
                              case target of
                                NONE => sz
                              | SOME t => let val aim = t - address
                                          in if aim > 128 orelse aim < ~127 then longSize cond else sz end
                            end
                          else
                            let
                              val addressInf = IntInf.fromInt address
                              val target =
                                if k <= i then SOME (IntInf.+ (IntInf.fromInt (lp + Array.sub (cum, k)), add))
                                else
                                  let val ot = IntInf.+ (IntInf.fromInt (lp + Array.sub (old, k)), add)
                                  in
                                    if stretch = 0 then SOME ot
                                    else if stretch < 0 orelse Array.sub (aligns, k) = Array.sub (aligns, i + 1)
                                    then SOME (IntInf.+ (ot, IntInf.fromInt stretch))
                                    else if IntInf.< (ot, addressInf) then NONE
                                    else SOME ot
                                  end
                            in
                              case target of
                                NONE => sz
                              | SOME t => let val aim = IntInf.- (t, addressInf)
                                          in if IntInf.> (aim, maxAim) orelse IntInf.< (aim, minAim) then longSize cond
                                             else sz end
                            end
                        end
              in
                if sz' <> sz then (changed := true; Array.update (sizes, i, sz')) else ();
                go (i + 1, checkedAdd (c, sz'))
              end
        in go (0, 0); passes := !passes + 1; !changed end
      fun loop () = if pass () then loop () else ()
      val () = loop ()

      fun addrOf (pos, k) = pos + Array.sub (cum, k)
      fun labelAddr l = addrOf (Array.sub (lpos, l), Array.sub (lk, l))
      val code = !code
      val total = checkedAdd (blen, Array.sub (cum, n))
      val out = Word8Array.array (total, 0w0)
      fun copy (from, to, at) =
        if to > from then Word8ArraySlice.copy {src = Word8ArraySlice.slice (code, from, SOME (to - from)), dst = out, di = at}
        else ()
      fun putByte (at, x) = Word8Array.update (out, at, Word8.fromInt x)
      fun patchInf (at, x, count) =
        if count <= 0 then ()
        else
          let val r = IntInf.toInt (IntInf.mod (x, two8))
          in putByte (at, r); patchInf (at + 1, IntInf.div (x, two8), count - 1) end
      fun putVec (at, v) = Word8Vector.appi (fn (j, w) => Word8Array.update (out, at + j, w)) v
      fun nops (at, count) =
        if count <= 0 then ()
        else if count >= 11 then (putVec (at, Vector.sub (nopPatterns, 10)); nops (at + 11, count - 11))
        else putVec (at, Vector.sub (nopPatterns, count - 1))
      val nshort = ref 0
      val nlong = ref 0
      val longFixups = ref []
      val last =
        Vector.foldli
          (fn (i, v, prev) =>
             let
               val pos = posOf v
               val at = pos + Array.sub (cum, i)
               val () = copy (prev, pos, prev + Array.sub (cum, i))
               val sz = Array.sub (sizes, i)
             in
               (case v of
                  Align {nops = isNops, afterData, ...} =>
                    if isNops andalso sz > 0 then
                      if afterData then (putByte (at, 0x90); nops (at + 1, sz - 1)) else nops (at, sz)
                    else ()
                | Branch {cond, label, add, ...} =>
                    if sz = 2 then
                      let val d = IntInf.+ (IntInf.fromInt (labelAddr label - (at + 2)), add)
                      in
                        nshort := !nshort + 1;
                        putByte (at, if cond < 0 then 0xEB else 0x70 + cond);
                        putByte (at + 1, IntInf.toInt d)
                      end
                    else
                      let
                        val opAt = if cond < 0 then (putByte (at, 0xE9); at + 1)
                                   else (putByte (at, 0x0F); putByte (at + 1, 0x80 + cond); at + 2)
                      in
                        nlong := !nlong + 1;
                        if inBuffer label then
                          let val d = IntInf.+ (IntInf.fromInt (labelAddr label - (at + sz)), add)
                          in
                            if X64.fitsS32 d then ()
                            else bad ("a jump to label " ^ Int.toString label ^ " does not reach");
                            patchInf (opAt, d, 4)
                          end
                        else longFixups := {offset = at + sz - 4, kind = X64.PLT32, referent = X64.ToLabel label,
                                            addend = IntInf.- (add, four), branch = true} :: !longFixups
                      end);
               pos
             end)
          0 vars
      val () = copy (last, blen, last + Array.sub (cum, n))

      (* the fixups: patched when resolvable, else kept *)
      fun place ({pos, k, kind, referent, addend, branch} : pending, kept) =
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
      val kept = List.foldl place [] (!fixups)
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
