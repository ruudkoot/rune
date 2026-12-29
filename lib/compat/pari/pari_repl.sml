(* REPL display options and automatic `Compiler.addPrettyPrinter` hook for
   `PariGen.t`.

   Implements: PARI_REPL *)
structure PariRepl :> PARI_REPL =
struct
  type print_options = {
    bitPrec : int,
    seriesPrec : int,
    maxChars : int
  }

  val defaultOptions : print_options = {
    bitPrec = 128,
    seriesPrec = 16,
    maxChars = 512
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun clampInt (lo : int, hi : int, v : int) : int =
    if v < lo then lo else if v > hi then hi else v

  fun buildCtx (opts : print_options) : PariGen.ctx =
    let
      val bdg = #budget PariGen.defaultCtx
      val maxBits = Int.min (BigFloat.maxPrecBits, #maxBits bdg)
      val maxSer = Int.max (1, #maxSeriesTerms bdg)
      val bits = clampInt (1, maxBits, #bitPrec opts)
      val sp = clampInt (1, maxSer, #seriesPrec opts)
    in
      PariGen.withSeriesPrec (PariGen.withBitPrec (PariGen.defaultCtx, bits), sp)
    end

  fun hexDigit (n : int) : char =
    if n < 10 then Char.chr (Char.ord #"0" + n)
    else Char.chr (Char.ord #"a" + (n - 10))

  fun escHex2 (b : int) : string =
    "\\x" ^ String.str (hexDigit (b div 16)) ^ String.str (hexDigit (b mod 16))

  fun escUnicode4 (cp : int) : string =
    let
      val d0 = (cp div 4096) mod 16
      val d1 = (cp div 256) mod 16
      val d2 = (cp div 16) mod 16
      val d3 = cp mod 16
    in
      "\\u" ^ String.str (hexDigit d0) ^ String.str (hexDigit d1)
      ^ String.str (hexDigit d2) ^ String.str (hexDigit d3)
    end

  (* Escape ASCII C0 (0x00..0x1f), DEL (0x7f), and UTF-8 C1 control characters
     (U+0080..U+009F = 0xC2 0x80..0x9F) to prevent terminal/ANSI injection. *)
  fun sanitizeText (s : string) : string =
    let
      val n = String.size s
      fun loop (i : int, acc : string list) : string =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val ch = String.sub (s, i)
            val b = Char.ord ch
          in
            if b < 32 orelse b = 127 then
              loop (i + 1, escHex2 b :: acc)
            else if b = 194 andalso i + 1 < n then
              let
                val b2 = Char.ord (String.sub (s, i + 1))
              in
                if b2 >= 128 andalso b2 <= 159 then
                  loop (i + 2, escUnicode4 b2 :: acc)
                else
                  loop (i + 1, String.str ch :: acc)
              end
            else
              loop (i + 1, String.str ch :: acc)
          end
    in
      loop (0, [])
    end

  fun isUtf8Cont (b : int) : bool =
    b >= 128 andalso b <= 191

  fun summarize (maxC : int, s : string) : string =
    if maxC > 0 andalso String.size s > maxC then
      if maxC <= 3 then
        String.substring ("...", 0, maxC)
      else
        let
          fun backOff (k : int) : int =
            if k > 0 andalso isUtf8Cont (Char.ord (String.sub (s, k))) then
              backOff (k - 1)
            else
              k
          val cut = backOff (maxC - 3)
        in
          String.substring (s, 0, cut) ^ "..."
        end
    else
      s

  fun fmtIntSafe (n : int) : string =
    let
      val z = IntInf.fromInt n
    in
      if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
      else IntInf.toString z
    end

  fun formatBounded (ctx : PariGen.ctx, maxDepth : int, maxC : int, g0 : PariGen.t) : string =
    let
      val limitOpt = if maxC > 0 then SOME (maxC + 4) else NONE
      val parts : string list ref = ref []
      val total : int ref = ref 0
      fun isFull () : bool =
        case limitOpt of
            NONE => false
          | SOME lim => !total > lim
      fun emit (s : string) : unit =
        if isFull () then ()
        else
          let
            val clean = sanitizeText s
          in
            parts := clean :: !parts;
            total := !total + String.size clean
          end
      fun emitSeq (d : int, openS : string, closeS : string, sep : string, len : int, get : int -> PariGen.t) : unit =
        let
          fun loop i =
            if i >= len orelse isFull () then ()
            else
              (if i > 0 then emit sep else ();
               go (d, get i);
               loop (i + 1))
        in
          emit openS;
          loop 0;
          if not (isFull ()) then emit closeS else ()
        end
      and go (d : int, g : PariGen.t) : unit =
        if isFull () then ()
        else if d <= 0 then emit "..."
        else
          case g of
              PariGen.GStr s =>
                let
                  val sPart =
                    case limitOpt of
                        SOME lim =>
                          if String.size s > lim + 4 then String.substring (s, 0, lim + 4)
                          else s
                      | NONE => s
                in
                  emit (PariGen.formatGen (ctx, PariGen.GStr sPart))
                end
            | PariGen.GVec v =>
                emitSeq (d - 1, "[", "]", ", ", Vector.length v, fn i => Vector.sub (v, i))
            | PariGen.GCol v =>
                emitSeq (d - 1, "[", "]~", ", ", Vector.length v, fn i => Vector.sub (v, i))
            | PariGen.GList xs =>
                let
                  fun loop [] _ = ()
                    | loop (x :: rest) first =
                        if isFull () then ()
                        else
                          (if not first then emit ", " else ();
                           go (d - 1, x);
                           loop rest false)
                in
                  emit "List([";
                  loop xs true;
                  if not (isFull ()) then emit "])" else ()
                end
            | PariGen.GVecSmall v =>
                let
                  val n = Vector.length v
                  fun loop i =
                    if i >= n orelse isFull () then ()
                    else
                      (if i > 0 then emit ", " else ();
                       emit (fmtIntSafe (Vector.sub (v, i)));
                       loop (i + 1))
                in
                  emit "Vecsmall([";
                  loop 0;
                  if not (isFull ()) then emit "])" else ()
                end
            | PariGen.GMat m =>
                let
                  val nr = Vector.length m
                in
                  if nr = 0 then emit "Mat([])"
                  else if Vector.length (Vector.sub (m, 0)) = 0 then emit "[;]"
                  else if nr = 1 then
                    let val r0 = Vector.sub (m, 0)
                    in emitSeq (d - 1, "Mat([", "])", ", ", Vector.length r0, fn j => Vector.sub (r0, j)) end
                  else
                    let
                      fun loopRow i =
                        if i >= nr orelse isFull () then ()
                        else
                          let
                            val row = Vector.sub (m, i)
                            val nc = Vector.length row
                            fun loopCol j =
                              if j >= nc orelse isFull () then ()
                              else
                                (if j > 0 then emit ", " else ();
                                 go (d - 1, Vector.sub (row, j));
                                 loopCol (j + 1))
                          in
                            if i > 0 then emit "; " else ();
                            loopCol 0;
                            loopRow (i + 1)
                          end
                    in
                      emit "[";
                      loopRow 0;
                      if not (isFull ()) then emit "]" else ()
                    end
                end
            | PariGen.GMap entries =>
                (case entries of
                     [] => emit "Map([])"
                   | [(k, v)] =>
                       (emit "Map(Mat(["; go (d - 1, k); emit ", "; go (d - 1, v);
                        if not (isFull ()) then emit "]))" else ())
                   | _ =>
                       let
                         fun loop [] _ = ()
                           | loop ((k, v) :: rest) first =
                               if isFull () then ()
                               else
                                 (if not first then emit "; " else ();
                                  go (d - 1, k);
                                  emit ", ";
                                  go (d - 1, v);
                                  loop rest false)
                       in
                         emit "Map([";
                         loop entries true;
                         if not (isFull ()) then emit "])" else ()
                       end)
            | PariGen.GPol (v, cs) =>
                (case limitOpt of
                     SOME lim =>
                       if Vector.length cs > lim + 8 then
                         let
                           val n = Vector.length cs
                           fun loop (i : int, first : bool) : unit =
                             if i < 0 orelse isFull () then
                               (if first andalso not (isFull ()) then emit "0" else ())
                             else
                               let
                                 val ci = Vector.sub (cs, i)
                                 val isZ =
                                   case ci of
                                       PariGen.GInt n => n = IntInf.fromInt 0
                                     | PariGen.GFrac r => Rational.isZero r
                                     | _ => false
                               in
                                 if isZ then loop (i - 1, first)
                                 else
                                   let
                                     val term =
                                       PariGen.formatGen (ctx, PariGen.GPol (v, Vector.tabulate (1, fn _ => ci)))
                                     val varPart =
                                       if i = 0 then ""
                                       else if i = 1 then "*" ^ v
                                       else "*" ^ v ^ "^" ^ fmtIntSafe i
                                   in
                                     if not first then emit " + " else ();
                                     emit (if i = 0 then term else "(" ^ term ^ ")" ^ varPart);
                                     loop (i - 1, false)
                                   end
                               end
                         in
                           loop (n - 1, true)
                         end
                       else emit (PariGen.formatGen (ctx, g))
                   | NONE => emit (PariGen.formatGen (ctx, g)))
            | PariGen.GPolMod (_, p, m) =>
                (emit "Mod("; go (d - 1, p); emit ", "; go (d - 1, m); emit ")")
            | PariGen.GRFrac (_, num, den) =>
                (emit "("; go (d - 1, num); emit ")/("; go (d - 1, den); emit ")")
            | PariGen.GQuad (p, a, b) =>
                (emit "Quad("; go (d - 1, p); emit ", "; go (d - 1, a); emit ", "; go (d - 1, b); emit ")")
            | _ =>
                emit (PariGen.formatGen (ctx, g))
      val () = go (maxDepth, g0)
    in
      String.concat (List.rev (!parts))
    end

  fun prettyPariGen (depth : int) () (g : PariGen.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val maxC = #maxChars opts
        val text =
          (let
             val ctx = buildCtx opts
             val raw = formatBounded (ctx, depth, maxC, g)
           in
             summarize (maxC, raw)
           end)
          handle MathError.Error {msg, ...} =>
                   summarize (maxC, sanitizeText ("<" ^ PariGen.typeName g ^ ": " ^ msg ^ ">"))
               | exn =>
                   summarize (maxC, sanitizeText ("<" ^ PariGen.typeName g ^ ": format error (" ^ exnName exn ^ ")>"))
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString text])
      end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyPariGen

  val () = installPrinters ()
end
