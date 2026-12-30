(* WHATWG HTML Living Standard section 13.5 Named Character References.
   Provides 106 legacy semicolon-less references and longest-prefix lookup
   over all 2,231 WHATWG character references.

   Basis-only and portable across all SML hosts. *)
structure EntitiesHtml =
struct
  type html_match = {
    name : string,
    value : string,
    consumed : int,
    terminated : bool
  }

  val htmlLegacyEntries : (string * string) vector =
    Vector.fromList
      [("AElig", "\195\134"),
       ("AMP", "&"),
       ("Aacute", "\195\129"),
       ("Acirc", "\195\130"),
       ("Agrave", "\195\128"),
       ("Aring", "\195\133"),
       ("Atilde", "\195\131"),
       ("Auml", "\195\132"),
       ("COPY", "\194\169"),
       ("Ccedil", "\195\135"),
       ("ETH", "\195\144"),
       ("Eacute", "\195\137"),
       ("Ecirc", "\195\138"),
       ("Egrave", "\195\136"),
       ("Euml", "\195\139"),
       ("GT", ">"),
       ("Iacute", "\195\141"),
       ("Icirc", "\195\142"),
       ("Igrave", "\195\140"),
       ("Iuml", "\195\143"),
       ("LT", "<"),
       ("Ntilde", "\195\145"),
       ("Oacute", "\195\147"),
       ("Ocirc", "\195\148"),
       ("Ograve", "\195\146"),
       ("Oslash", "\195\152"),
       ("Otilde", "\195\149"),
       ("Ouml", "\195\150"),
       ("QUOT", "\""),
       ("REG", "\194\174"),
       ("THORN", "\195\158"),
       ("Uacute", "\195\154"),
       ("Ucirc", "\195\155"),
       ("Ugrave", "\195\153"),
       ("Uuml", "\195\156"),
       ("Yacute", "\195\157"),
       ("aacute", "\195\161"),
       ("acirc", "\195\162"),
       ("acute", "\194\180"),
       ("aelig", "\195\166"),
       ("agrave", "\195\160"),
       ("amp", "&"),
       ("aring", "\195\165"),
       ("atilde", "\195\163"),
       ("auml", "\195\164"),
       ("brvbar", "\194\166"),
       ("ccedil", "\195\167"),
       ("cedil", "\194\184"),
       ("cent", "\194\162"),
       ("copy", "\194\169"),
       ("curren", "\194\164"),
       ("deg", "\194\176"),
       ("divide", "\195\183"),
       ("eacute", "\195\169"),
       ("ecirc", "\195\170"),
       ("egrave", "\195\168"),
       ("eth", "\195\176"),
       ("euml", "\195\171"),
       ("frac12", "\194\189"),
       ("frac14", "\194\188"),
       ("frac34", "\194\190"),
       ("gt", ">"),
       ("iacute", "\195\173"),
       ("icirc", "\195\174"),
       ("iexcl", "\194\161"),
       ("igrave", "\195\172"),
       ("iquest", "\194\191"),
       ("iuml", "\195\175"),
       ("laquo", "\194\171"),
       ("lt", "<"),
       ("macr", "\194\175"),
       ("micro", "\194\181"),
       ("middot", "\194\183"),
       ("nbsp", "\194\160"),
       ("not", "\194\172"),
       ("ntilde", "\195\177"),
       ("oacute", "\195\179"),
       ("ocirc", "\195\180"),
       ("ograve", "\195\178"),
       ("ordf", "\194\170"),
       ("ordm", "\194\186"),
       ("oslash", "\195\184"),
       ("otilde", "\195\181"),
       ("ouml", "\195\182"),
       ("para", "\194\182"),
       ("plusmn", "\194\177"),
       ("pound", "\194\163"),
       ("quot", "\""),
       ("raquo", "\194\187"),
       ("reg", "\194\174"),
       ("sect", "\194\167"),
       ("shy", "\194\173"),
       ("sup1", "\194\185"),
       ("sup2", "\194\178"),
       ("sup3", "\194\179"),
       ("szlig", "\195\159"),
       ("thorn", "\195\190"),
       ("times", "\195\151"),
       ("uacute", "\195\186"),
       ("ucirc", "\195\187"),
       ("ugrave", "\195\185"),
       ("uml", "\194\168"),
       ("uuml", "\195\188"),
       ("yacute", "\195\189"),
       ("yen", "\194\165"),
       ("yuml", "\195\191")]

  fun compareSlice (s : string, off : int, len : int, target : string) : order =
    let
      val tlen = String.size target
      val minLen = if len < tlen then len else tlen
      fun loop i =
        if i >= minLen then Int.compare (len, tlen)
        else
          let
            val c1 = String.sub (s, off + i)
            val c2 = String.sub (target, i)
          in
            if c1 = c2 then loop (i + 1)
            else if Char.< (c1, c2) then LESS
            else GREATER
          end
    in
      loop 0
    end

  fun lookupHtmlLegacy name =
    let
      val t = htmlLegacyEntries
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (n, v) = Vector.sub (t, mid)
          in
            case String.compare (name, n) of
              EQUAL => SOME v
            | LESS => go (lo, mid)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length t)
    end

  fun findLegacySlice (s : string, off : int, len : int) : (string * string) option =
    let
      val t = htmlLegacyEntries
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val pair as (n, _) = Vector.sub (t, mid)
          in
            case compareSlice (s, off, len, n) of
              EQUAL => SOME pair
            | LESS => go (lo, mid)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length t)
    end

  fun findTerminatedSlice (s : string, off : int, len : int) : (string * string) option =
    let
      val t = EntitiesData.table ()
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (n, bare, _, mask) = Vector.sub (t, mid)
          in
            case compareSlice (s, off, len, n) of
              EQUAL =>
                if Word.andb (mask, 0w1) <> 0w0 then SOME (n, bare) else NONE
            | LESS => go (lo, mid)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length t)
    end

  fun isAsciiAlpha c =
    let val k = Char.ord c
    in (k >= 65 andalso k <= 90)
       orelse (k >= 97 andalso k <= 122)
    end

  fun isAsciiAlnum c =
    let val k = Char.ord c
    in (k >= 48 andalso k <= 57)
       orelse (k >= 65 andalso k <= 90)
       orelse (k >= 97 andalso k <= 122)
    end

  (* WHATWG HTML section 13.5 entity name length bounds:
     terminated names are 2..31 chars (`CounterClockwiseContourIntegral` = 31);
     legacy semicolon-less names are 2..6 chars. *)
  val minNameLen = 2
  val maxTerminatedLen = 31
  val maxLegacyLen = 6

  fun matchLegacy (s, offset, alnumLen) =
    let
      val maxL = if alnumLen > maxLegacyLen then maxLegacyLen else alnumLen
      fun tryLen L =
        if L < minNameLen then NONE
        else
          case findLegacySlice (s, offset, L) of
            SOME (name, v) =>
              SOME {
                name = name,
                value = v,
                consumed = L,
                terminated = false
              }
          | NONE => tryLen (L - 1)
    in
      tryLen maxL
    end

  fun matchHtmlPrefix (s, offset) =
    let
      val n = String.size s
    in
      if offset < 0 orelse offset >= n then NONE
      else if not (isAsciiAlpha (String.sub (s, offset))) then NONE
      else
        let
          (* Bound scanning to maxTerminatedLen + 1 so adversarial long
             alphanumeric runs stay O(1) with zero substring allocations. *)
          val scanCap = maxTerminatedLen + 1
          val limit = if n - offset > scanCap then offset + scanCap else n
          fun scanAlnum i =
            if i < limit andalso isAsciiAlnum (String.sub (s, i)) then
              scanAlnum (i + 1)
            else i
          val endAlnum = scanAlnum (offset + 1)
          val alnumLen = endAlnum - offset
        in
          if alnumLen < minNameLen then NONE
          else if alnumLen <= maxTerminatedLen
                  andalso endAlnum < n
                  andalso String.sub (s, endAlnum) = #";" then
            case findTerminatedSlice (s, offset, alnumLen) of
              SOME (name, v) =>
                SOME {
                  name = name,
                  value = v,
                  consumed = alnumLen + 1,
                  terminated = true
                }
            | NONE => matchLegacy (s, offset, alnumLen)
          else
            matchLegacy (s, offset, alnumLen)
        end
    end
end
