(* Implements: ASN1_PATH *)
structure Asn1Path :> ASN1_PATH =
struct
  datatype segment =
      Index of int
    | Field of string
    | ByTag of Asn1Tag.tag
    | PemIndex of int
    | Wildcard
    | Recursive

  type path = segment list

  fun pathFail msg =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Path, code = "E_PATH", message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  val root : path = []
  fun fromSegments segs = segs
  fun segments p = p
  fun index (p, i) = p @ [Index i]
  fun field (p, nm) = p @ [Field nm]
  fun byTag (p, tg) = p @ [ByTag tg]

  fun isConcrete p =
    not (List.exists (fn Wildcard => true | Recursive => true | _ => false) p)

  fun parseSignedInt s =
    let
      val t = Ascii.trim s
      val n = size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, s0) = if String.sub (t, 0) = #"-" then (true, 1) else (false, 0)
        in
          if s0 >= n then NONE
          else
            let
              fun lp i acc =
                if i >= n then SOME (if neg then ~acc else acc)
                else
                  let val c = String.sub (t, i)
                  in if Ascii.isDigit c then lp (i + 1) (acc * 10 + (ord c - ord #"0")) else NONE end
            in lp s0 0 end
        end
    end

  fun parseSeg s =
    let val t = Ascii.trim s
    in
      if t = "" then pathFail "empty path segment"
      else if t = "*" then Wildcard
      else if t = ".." then Recursive
      else if Ascii.startsWith {prefix = "#pem[", text = t} andalso Ascii.endsWith {suffix = "]", text = t} then
        let val inner = String.substring (t, 5, size t - 6)
        in
          case parseSignedInt inner of
              SOME k => if k >= 0 then PemIndex k else pathFail "negative #pem index"
            | NONE => pathFail ("invalid #pem index '" ^ inner ^ "'")
        end
      else if String.sub (t, 0) = #"[" andalso String.sub (t, size t - 1) = #"]" then
        let val inner = String.substring (t, 1, size t - 2)
        in
          case parseSignedInt inner of
              SOME k => Index k
            | NONE => pathFail ("invalid index segment '" ^ t ^ "'")
        end
      else if String.sub (t, 0) = #"@" andalso Ascii.endsWith {suffix = ")", text = t} then
        let
          fun findLP i =
            if i >= size t then NONE
            else if String.sub (t, i) = #"(" then SOME i
            else findLP (i + 1)
        in
          case findLP 1 of
              NONE => pathFail ("malformed tag segment '" ^ t ^ "'")
            | SOME lp =>
                let
                  val clsStr = String.substring (t, 1, lp - 1)
                  val numStr = String.substring (t, lp + 1, size t - lp - 2)
                  val cls =
                    case clsStr of
                        "univ" => Asn1Tag.Universal
                      | "app" => Asn1Tag.Application
                      | "ctx" => Asn1Tag.Context
                      | "priv" => Asn1Tag.Private
                      | _ => pathFail ("unknown tag class '@" ^ clsStr ^ "'")
                in
                  case parseSignedInt numStr of
                      SOME k => if k >= 0 then ByTag (Asn1Tag.make (cls, false, k))
                                else pathFail "negative tag number in path"
                    | NONE => pathFail ("invalid tag number '" ^ numStr ^ "'")
                end
        end
      else Field t
    end

  fun parse s =
    let
      val t = Ascii.trim s
    in
      if t = "" orelse t = "/" then []
      else
        let
          val body = if String.sub (t, 0) = #"/" then String.substring (t, 1, size t - 1) else t
          val parts = String.fields (fn c => c = #"/") body
        in
          List.map parseSeg parts
        end
    end

  fun segToString seg =
    case seg of
        Index i => "[" ^ (if i < 0 then "-" ^ Int.toString (~i) else Int.toString i) ^ "]"
      | Field s => s
      | PemIndex i => "#pem[" ^ Int.toString i ^ "]"
      | Wildcard => "*"
      | Recursive => ".."
      | ByTag tg =>
          let
            val cls =
              case #tagClass tg of
                  Asn1Tag.Universal => "univ"
                | Asn1Tag.Application => "app"
                | Asn1Tag.Context => "ctx"
                | Asn1Tag.Private => "priv"
          in "@" ^ cls ^ "(" ^ IntInf.toString (#number tg) ^ ")" end

  fun toString [] = ""
    | toString segs = String.concatWith "/" (List.map segToString segs)

  fun tagOfTlv (Asn1.TlvPrimitive {tag, ...}) = tag
    | tagOfTlv (Asn1.TlvConstructed {tag, ...}) = tag

  fun childrenOf (Asn1.TlvConstructed {children, ...}) = children
    | childrenOf (Asn1.TlvPrimitive _) = []

  fun nthRel (xs, i) =
    let
      val n = length xs
      val idx = if i < 0 then n + i else i
    in
      if idx < 0 orelse idx >= n then NONE else SOME (List.nth (xs, idx))
    end

  fun getTlv (p, rootTlv) =
    let
      fun step ([], cur) = SOME cur
        | step (Index i :: rest, cur) =
            (case nthRel (childrenOf cur, i) of
                 SOME ch => step (rest, ch)
               | NONE => NONE)
        | step (ByTag tg :: rest, cur) =
            (case List.find (fn ch => Asn1Tag.sameIdentity (tagOfTlv ch, tg)) (childrenOf cur) of
                 SOME ch => step (rest, ch)
               | NONE => NONE)
        | step (PemIndex 0 :: rest, cur) = step (rest, cur)
        | step (PemIndex _ :: _, _) = NONE
        | step _ = NONE
    in
      step (p, rootTlv)
    end

  fun descendants t =
    t :: List.concat (List.map descendants (childrenOf t))

  fun getAllTlv (p, rootTlv) =
    let
      fun step ([], nodes) = nodes
        | step (Index i :: rest, nodes) =
            step (rest, List.mapPartial (fn nd => nthRel (childrenOf nd, i)) nodes)
        | step (ByTag tg :: rest, nodes) =
            step (rest, List.concat (List.map (fn nd =>
              List.filter (fn ch => Asn1Tag.sameIdentity (tagOfTlv ch, tg)) (childrenOf nd)) nodes))
        | step (Wildcard :: rest, nodes) =
            step (rest, List.concat (List.map childrenOf nodes))
        | step (Recursive :: rest, nodes) =
            step (rest, List.concat (List.map descendants nodes))
        | step (PemIndex 0 :: rest, nodes) = step (rest, nodes)
        | step _ = []
    in
      step (p, [rootTlv])
    end

  fun existsTlv (p, t) = isSome (getTlv (p, t))

  fun segEqual (Index a, Index b) = a = b
    | segEqual (Field a, Field b) = a = b
    | segEqual (ByTag a, ByTag b) = Asn1Tag.sameIdentity (a, b)
    | segEqual (PemIndex a, PemIndex b) = a = b
    | segEqual (Wildcard, Wildcard) = true
    | segEqual (Recursive, Recursive) = true
    | segEqual _ = false

  fun equal ([], []) = true
    | equal (a :: xs, b :: ys) = segEqual (a, b) andalso equal (xs, ys)
    | equal _ = false
end
