(* Type-safe 64-bit genomic positions, spans, strands, and regions. *)

(* Implements: BIO_COORD *)
structure BioCoord :> BIO_COORD =
struct
  datatype strand =
      Plus
    | Minus
    | Unstranded

  type pos = Int64.int
  type span = Int64.int * Int64.int
  type region = {
    chrom : string,
    span : span,
    strand : strand
  }

  val zero64 : Int64.int = Int64.fromInt 0
  val one64 : Int64.int = Int64.fromInt 1

  fun coordError (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.Coordinate,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun posFromZero (p : Int64.int) : pos =
    if Int64.< (p, zero64) then
      coordError ("NEGATIVE_POS", "0-based coordinate must be >= 0, got " ^ Int64.toString p)
    else p

  fun posFromOne (p : Int64.int) : pos =
    if Int64.< (p, one64) then
      coordError ("INVALID_ONE_BASED_POS", "1-based coordinate must be >= 1, got " ^ Int64.toString p)
    else Int64.- (p, one64)

  fun posToZero (p : pos) : Int64.int = p

  fun posToOne (p : pos) : Int64.int =
    Int64.+ (p, one64)
    handle Overflow => coordError ("COORD_OVERFLOW", "1-based coordinate overflows Int64")

  fun fromZeroHalfOpen {start : Int64.int, stop : Int64.int} : span =
    if Int64.< (start, zero64) then
      coordError ("NEGATIVE_SPAN_START", "0-based span start must be >= 0, got " ^ Int64.toString start)
    else if Int64.< (stop, start) then
      coordError ("INVERTED_SPAN", "0-based span stop (" ^ Int64.toString stop ^ ") < start (" ^ Int64.toString start ^ ")")
    else (start, stop)

  fun fromOneClosed {start : Int64.int, stop : Int64.int} : span =
    if Int64.< (start, one64) then
      coordError ("INVALID_ONE_BASED_START", "1-based closed start must be >= 1, got " ^ Int64.toString start)
    else if Int64.< (stop, start) then
      coordError ("INVERTED_SPAN", "1-based closed stop (" ^ Int64.toString stop ^ ") < start (" ^ Int64.toString start ^ ")")
    else (Int64.- (start, one64), stop)

  fun pointZero (p : Int64.int) : span =
    if Int64.< (p, zero64) then
      coordError ("NEGATIVE_POINT", "0-based point coordinate must be >= 0, got " ^ Int64.toString p)
    else (p, p)

  fun toZeroHalfOpen ((start, stop) : span) = {start = start, stop = stop}

  fun toOneClosed ((start, stop) : span) =
    if start = stop then NONE
    else SOME {start = Int64.+ (start, one64), stop = stop}

  fun spanLength ((start, stop) : span) : Int64.int = Int64.- (stop, start)

  fun isEmptySpan ((start, stop) : span) : bool = (start = stop)

  fun spanOverlaps ((s1, e1) : span, (s2, e2) : span) : bool =
    if s1 = e1 andalso s2 = e2 then s1 = s2
    else if s1 < e1 andalso s2 < e2 then Int64.< (s1, e2) andalso Int64.< (s2, e1)
    else false

  fun spanContains ((s1, e1) : span, (s2, e2) : span) : bool =
    Int64.<= (s1, s2) andalso Int64.<= (e2, e1)

  fun spanDistance ((s1, e1) : span, (s2, e2) : span) : Int64.int =
    if Int64.<= (e1, s2) then Int64.- (s2, e1)
    else if Int64.<= (e2, s1) then Int64.- (s1, e2)
    else zero64

  fun spanIntersect (a as (s1, e1) : span, b as (s2, e2) : span) : span option =
    if spanOverlaps (a, b) then
      SOME (Int64.max (s1, s2), Int64.min (e1, e2))
    else NONE

  fun compareSpan ((s1, e1) : span, (s2, e2) : span) : order =
    case Int64.compare (s1, s2) of
      EQUAL => Int64.compare (e1, e2)
    | ord => ord

  fun compareStrand (Plus, Plus) = EQUAL
    | compareStrand (Plus, _) = LESS
    | compareStrand (Minus, Plus) = GREATER
    | compareStrand (Minus, Minus) = EQUAL
    | compareStrand (Minus, Unstranded) = LESS
    | compareStrand (Unstranded, Unstranded) = EQUAL
    | compareStrand (Unstranded, _) = GREATER

  fun makeRegion {chrom : string, span : span, strand : strand} : region =
    if chrom = "" then
      coordError ("EMPTY_CHROM", "region chromosome/contig name must not be empty")
    else {chrom = chrom, span = span, strand = strand}

  fun regionChrom (r : region) : string = #chrom r
  fun regionSpan (r : region) : span = #span r
  fun regionStrand (r : region) : strand = #strand r
  fun regionLength (r : region) : Int64.int = spanLength (#span r)

  fun regionOverlaps {strandAware : bool} (a : region, b : region) : bool =
    #chrom a = #chrom b
    andalso (not strandAware orelse #strand a = #strand b)
    andalso spanOverlaps (#span a, #span b)

  fun compareRegion (a : region, b : region) : order =
    case String.compare (#chrom a, #chrom b) of
      EQUAL =>
        (case compareSpan (#span a, #span b) of
           EQUAL => compareStrand (#strand a, #strand b)
         | ord => ord)
    | ord => ord

  fun strandToChar Plus = #"+"
    | strandToChar Minus = #"-"
    | strandToChar Unstranded = #"."

  fun strandFromChar #"+" = Plus
    | strandFromChar #"-" = Minus
    | strandFromChar #"." = Unstranded
    | strandFromChar c =
        coordError ("INVALID_STRAND", "expected '+', '-', or '.', got '" ^ Char.toString c ^ "'")

  local
    fun rfindColon (s : string, i : int) : int option =
      if i < 0 then NONE
      else if String.sub (s, i) = #":" then SOME i
      else rfindColon (s, i - 1)

    fun findDash (s : string, i : int, n : int) : int option =
      if i >= n then NONE
      else if String.sub (s, i) = #"-" then SOME i
      else findDash (s, i + 1, n)

    fun parsePosDigits (orig : string, s : string) : Int64.int =
      let
        val n = String.size s
        fun allDigits i =
          if i >= n then true
          else Ascii.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
      in
        if n = 0 orelse not (allDigits 0) then
          coordError ("INVALID_REGION", "malformed coordinate in region '" ^ orig ^ "'")
        else
          (case Int64.fromString s of
             SOME v => v
           | NONE => coordError ("INVALID_REGION", "invalid coordinate in region '" ^ orig ^ "'"))
          handle Overflow => coordError ("COORD_OVERFLOW", "coordinate overflows Int64 in region '" ^ orig ^ "'")
      end
  in
    fun parseRegion (raw : string) : {chrom : string, span : span option, strand : strand} =
      let
        val s = Ascii.trim raw
        val n = String.size s
      in
        if n = 0 then
          coordError ("INVALID_REGION", "empty region string")
        else
          case rfindColon (s, n - 1) of
            NONE =>
              {chrom = s, span = NONE, strand = Unstranded}
          | SOME c1 =>
              let
                val tail = String.extract (s, c1 + 1, NONE)
                val (head, st, okStrand) =
                  if (tail = "+" orelse tail = "-" orelse tail = ".") andalso c1 > 0 then
                    (case rfindColon (s, c1 - 1) of
                       SOME c2 => (String.substring (s, 0, c1), strandFromChar (String.sub (tail, 0)), true)
                     | NONE => (s, Unstranded, false))
                  else (s, Unstranded, false)
                val colonIdx =
                  if okStrand then
                    (case rfindColon (head, String.size head - 1) of
                       SOME c2 => c2
                     | NONE => coordError ("INVALID_REGION", "malformed region '" ^ raw ^ "'"))
                  else c1
                val chrom = String.substring (head, 0, colonIdx)
                val rangeStr = String.extract (head, colonIdx + 1, NONE)
                val rLen = String.size rangeStr
              in
                if chrom = "" orelse rLen = 0 then
                  coordError ("INVALID_REGION", "malformed region '" ^ raw ^ "'")
                else
                  case findDash (rangeStr, 0, rLen) of
                    NONE =>
                      let
                        val p = parsePosDigits (raw, rangeStr)
                      in
                        {chrom = chrom, span = SOME (fromOneClosed {start = p, stop = p}), strand = st}
                      end
                  | SOME d =>
                      let
                        val aStr = String.substring (rangeStr, 0, d)
                        val bStr = String.extract (rangeStr, d + 1, NONE)
                        val a = parsePosDigits (raw, aStr)
                        val b = parsePosDigits (raw, bStr)
                      in
                        {chrom = chrom, span = SOME (fromOneClosed {start = a, stop = b}), strand = st}
                      end
              end
      end
  end

  fun formatRegion (r : region) : string =
    let
      val base =
        case toOneClosed (#span r) of
          SOME {start, stop} =>
            #chrom r ^ ":" ^ Int64.toString start ^ "-" ^ Int64.toString stop
        | NONE =>
            let val p = posToOne (#1 (#span r))
            in #chrom r ^ ":" ^ Int64.toString p end
    in
      case #strand r of
        Unstranded => base
      | Plus => base ^ ":+"
      | Minus => base ^ ":-"
    end
end
