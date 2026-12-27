(* Unicode 18.0.0 IDNA property lookups over lazily decoded IdnaData tables
   (docs/plans/lib/idna.md, M3). *)

(* Implements: IDNA_TABLE *)
structure IdnaTable :> IDNA_TABLE =
struct
  structure D = IdnaData

  val version = D.version

  datatype uts46_status =
      Valid
    | Ignored
    | Mapped of int list
    | Deviation of int list
    | Disallowed

  datatype idna2008_category =
      PValid
    | ContextJ
    | ContextO
    | Disallowed2008
    | Unassigned

  datatype bidi_class =
      BidiL
    | BidiR
    | BidiAL
    | BidiEN
    | BidiES
    | BidiCS
    | BidiET
    | BidiON
    | BidiBN
    | BidiNSM
    | BidiAN
    | BidiOther

  datatype joining_type =
      JoinU
    | JoinC
    | JoinT
    | JoinL
    | JoinR
    | JoinD

  (* Binary search over triples (lo, hi, value); returns 0 when absent. *)
  fun lookupRange (v : int vector) (c : int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then 0
        else
          let val m = (lo + hi) div 2
          in
            if c < Vector.sub (v, 3 * m) then go (lo, m)
            else if c > Vector.sub (v, 3 * m + 1) then go (m + 1, hi)
            else Vector.sub (v, 3 * m + 2)
          end
    in
      go (0, Vector.length v div 3)
    end

  (* Binary search over single-code-point mapped runs (lo, hi, step, d). *)
  fun lookupSingleMap (c : int) : int option =
    let
      val v = D.mappedSingle ()
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val m = (lo + hi) div 2
            val a = Vector.sub (v, 4 * m)
            val b = Vector.sub (v, 4 * m + 1)
          in
            if c < a then go (lo, m)
            else if c > b then go (m + 1, hi)
            else
              let
                val step = Vector.sub (v, 4 * m + 2)
                val d = Vector.sub (v, 4 * m + 3)
              in
                if step = 0 then SOME d
                else if step = 1 then SOME (c + d)
                else if (c - a) mod step = 0 then SOME (c + d)
                else NONE
              end
          end
    in
      go (0, Vector.length v div 4)
    end

  (* Lazily unpack multi-code-point mapped entries into parallel vectors. *)
  val multiMaps : unit -> int vector * int vector * int vector =
    D.once (fn () =>
      let
        val v = D.mappedMulti ()
        val n = Vector.length v
        fun go (i, prev, srcs, starts, targets, at) =
          if i >= n then
            (Vector.fromList (List.rev srcs),
             Vector.fromList (List.rev (at :: starts)),
             Vector.fromList (List.rev targets))
          else
            let
              val c = prev + Vector.sub (v, i)
              val len = Vector.sub (v, i + 1)
              fun copy (k, acc) =
                if k = len then acc
                else copy (k + 1, Vector.sub (v, i + 2 + k) :: acc)
            in
              go (i + 2 + len, c, c :: srcs, at :: starts, copy (0, targets), at + len)
            end
      in
        go (0, 0, [], [], [], 0)
      end)

  fun lookupMultiMap (c : int) : int list option =
    let
      val (srcs, starts, targets) = multiMaps ()
      fun slice (k, stop, acc) =
        if k >= stop then List.rev acc
        else slice (k + 1, stop, Vector.sub (targets, k) :: acc)
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val m = (lo + hi) div 2
            val s = Vector.sub (srcs, m)
          in
            if c < s then go (lo, m)
            else if c > s then go (m + 1, hi)
            else SOME (slice (Vector.sub (starts, m), Vector.sub (starts, m + 1), []))
          end
    in
      go (0, Vector.length srcs)
    end

  fun statusCode (cp : int) : int =
    if cp < 0 orelse cp > 0x10FFFF then 0
    else lookupRange (D.uts46Status ()) cp

  fun uts46Status (cp : int) : uts46_status =
    if cp < 0 orelse cp > 0x10FFFF then Disallowed
    else if cp < 0x80 then
      if cp >= 0x41 andalso cp <= 0x5A then Mapped [cp + 32]
      else Valid
    else
      case statusCode cp of
        0 => Disallowed
      | 1 => Valid
      | 2 => Valid
      | 3 => Valid
      | 4 => Ignored
      | 5 =>
          (case lookupSingleMap cp of
             SOME m => Mapped [m]
           | NONE =>
               (case lookupMultiMap cp of
                  SOME ms => Mapped ms
                | NONE => Disallowed))
      | 6 =>
          (case cp of
             0x00DF => Deviation [0x0073, 0x0073]
           | 0x03C2 => Deviation [0x03C3]
           | 0x200C => Deviation []
           | 0x200D => Deviation []
           | _ => Disallowed)
      | _ => Disallowed

  fun isNv8 (cp : int) : bool =
    if cp < 0 orelse cp > 0x10FFFF then false
    else if cp < 0x80 then
      not (cp = 0x2D orelse cp = 0x2E
           orelse (cp >= 0x30 andalso cp <= 0x39)
           orelse (cp >= 0x41 andalso cp <= 0x5A)
           orelse (cp >= 0x61 andalso cp <= 0x7A))
    else statusCode cp = 2

  fun isXv8 (cp : int) : bool =
    if cp < 0x80 orelse cp > 0x10FFFF then false
    else statusCode cp = 3

  fun idna2008Category (cp : int) : idna2008_category =
    if cp < 0 orelse cp > 0x10FFFF then Unassigned
    else if cp < 0x80 then
      if cp = 0x2D orelse (cp >= 0x30 andalso cp <= 0x39) orelse (cp >= 0x61 andalso cp <= 0x7A) then PValid
      else Disallowed2008
    else
      case lookupRange (D.idna2008 ()) cp of
        0 => Unassigned
      | 1 => PValid
      | 2 => ContextJ
      | 3 => ContextO
      | _ => Disallowed2008

  fun bidiClass (cp : int) : bidi_class =
    case Bidi.bidiClass cp of
      Bidi.L => BidiL
    | Bidi.R => BidiR
    | Bidi.AL => BidiAL
    | Bidi.EN => BidiEN
    | Bidi.ES => BidiES
    | Bidi.CS => BidiCS
    | Bidi.ET => BidiET
    | Bidi.ON => BidiON
    | Bidi.BN => BidiBN
    | Bidi.NSM => BidiNSM
    | Bidi.AN => BidiAN
    | _ => BidiOther

  fun isBidiDomainChar (cp : int) : bool =
    if cp < 0x0590 then false
    else
      case bidiClass cp of
        BidiR => true
      | BidiAL => true
      | BidiAN => true
      | _ => false

  fun joiningType (cp : int) : joining_type =
    case Script.joiningType cp of
      Script.JoinU => JoinU
    | Script.JoinC => JoinC
    | Script.JoinT => JoinT
    | Script.JoinL => JoinL
    | Script.JoinR => JoinR
    | Script.JoinD => JoinD

  fun isGreekScript cp = Script.script cp = "Grek"
  fun isHebrewScript cp = Script.script cp = "Hebr"
  fun isJapaneseOrHanScript cp =
    let val sc = Script.script cp
    in sc = "Hira" orelse sc = "Kana" orelse sc = "Hani" end

  fun decimalZeroBase (cp : int) : int option =
    if cp >= 0x30 andalso cp <= 0x39 then SOME 0x30
    else if cp < 0x80 orelse cp > 0x10FFFF then NONE
    else
      let
        val v = D.decimalZeroBases ()
        val n = Vector.length v
        fun go (lo, hi) =
          if lo >= hi then NONE
          else
            let
              val m = (lo + hi) div 2
              val base = Vector.sub (v, m)
            in
              if cp < base then go (lo, m)
              else if cp >= base + 10 then go (m + 1, hi)
              else SOME base
            end
      in
        go (0, n)
      end
end
