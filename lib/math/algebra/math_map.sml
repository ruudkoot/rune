(* First-class immutable mathematical maps, homomorphisms, and isomorphisms. *)

structure MathMap :> MATH_MAP =
struct
  datatype hom_kind =
      GeneralMap
    | GroupHom
    | RingHom
    | FieldHom
    | ModuleHom
    | AlgebraHom
    | SchemeMap

  type ('a, 'b) map = {
    domainName : string,
    codomainName : string,
    applyOpt : 'a -> 'b option,
    preimageOpt : ('b -> 'a option) option
  }

  type ('a, 'b) hom = {
    kind : hom_kind,
    map : ('a, 'b) map,
    isInjectiveOpt : bool option,
    isSurjectiveOpt : bool option,
    kernelGensOpt : 'a list option,
    imageGensOpt : 'b list option
  }

  type ('a, 'b) iso = {
    forward : ('a, 'b) hom,
    backward : ('b, 'a) hom
  }

  fun totalMap ({domainName, codomainName, apply, preimageOpt} : {
    domainName : string,
    codomainName : string,
    apply : 'a -> 'b,
    preimageOpt : ('b -> 'a option) option
  }) : ('a, 'b) map = {
    domainName = domainName,
    codomainName = codomainName,
    applyOpt = fn x => SOME (apply x),
    preimageOpt = preimageOpt
  }

  fun partialMap (r : ('a, 'b) map) : ('a, 'b) map = r

  fun identityMap (name : string) : ('a, 'a) map = {
    domainName = name,
    codomainName = name,
    applyOpt = SOME,
    preimageOpt = SOME SOME
  }

  fun makeHom (r : ('a, 'b) hom) : ('a, 'b) hom = r

  fun identityHom (kind : hom_kind, name : string) : ('a, 'a) hom = {
    kind = kind,
    map = identityMap name,
    isInjectiveOpt = SOME true,
    isSurjectiveOpt = SOME true,
    kernelGensOpt = NONE,
    imageGensOpt = NONE
  }

  fun makeIso (fwd : ('a, 'b) hom, bwd : ('b, 'a) hom) : ('a, 'b) iso =
    let
      val fMap = #map fwd
      val bMap = #map bwd
      val fMap' : ('a, 'b) map = {
        domainName = #domainName fMap,
        codomainName = #codomainName fMap,
        applyOpt = #applyOpt fMap,
        preimageOpt =
          case #preimageOpt fMap of
            SOME p => SOME p
          | NONE => SOME (#applyOpt bMap)
      }
      val bMap' : ('b, 'a) map = {
        domainName = #domainName bMap,
        codomainName = #codomainName bMap,
        applyOpt = #applyOpt bMap,
        preimageOpt =
          case #preimageOpt bMap of
            SOME p => SOME p
          | NONE => SOME (#applyOpt fMap)
      }
      val fwd' : ('a, 'b) hom = {
        kind = #kind fwd,
        map = fMap',
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = #kernelGensOpt fwd,
        imageGensOpt = #imageGensOpt fwd
      }
      val bwd' : ('b, 'a) hom = {
        kind = #kind bwd,
        map = bMap',
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = #kernelGensOpt bwd,
        imageGensOpt = #imageGensOpt bwd
      }
    in
      {forward = fwd', backward = bwd'}
    end

  fun apply (m : ('a, 'b) map, x : 'a) : 'b =
    case #applyOpt m x of
      SOME y => y
    | NONE =>
        MathError.raiseError
          (MathError.Domain, "MathMap.apply",
           "element outside domain of map " ^ #domainName m ^ " -> " ^ #codomainName m)

  fun applyHom (h : ('a, 'b) hom, x : 'a) : 'b =
    case #applyOpt (#map h) x of
      SOME y => y
    | NONE =>
        MathError.raiseError
          (MathError.Domain, "MathMap.applyHom",
           "element outside domain of homomorphism "
           ^ #domainName (#map h) ^ " -> " ^ #codomainName (#map h))

  fun preimage (m : ('a, 'b) map, y : 'b) : 'a option =
    case #preimageOpt m of
      SOME f => f y
    | NONE =>
        MathError.raiseError
          (MathError.Unsupported, "MathMap.preimage",
           "map " ^ #domainName m ^ " -> " ^ #codomainName m ^ " has no preimage oracle")

  fun preimageHom (h : ('a, 'b) hom, y : 'b) : 'a option =
    case #preimageOpt (#map h) of
      SOME f => f y
    | NONE =>
        MathError.raiseError
          (MathError.Unsupported, "MathMap.preimageHom",
           "homomorphism " ^ #domainName (#map h) ^ " -> " ^ #codomainName (#map h)
           ^ " has no preimage oracle")

  fun composeMap (f : ('a, 'b) map, g : ('b, 'c) map) : ('a, 'c) map = {
    domainName = #domainName f,
    codomainName = #codomainName g,
    applyOpt = fn x =>
      case #applyOpt f x of
        NONE => NONE
      | SOME y => #applyOpt g y,
    preimageOpt =
      case (#preimageOpt f, #preimageOpt g) of
        (SOME pf, SOME pg) =>
          SOME (fn z =>
            case pg z of
              NONE => NONE
            | SOME y => pf y)
      | _ => NONE
  }

  fun meetKind (k1 : hom_kind, k2 : hom_kind) : hom_kind =
    if k1 = k2 then k1
    else
      case (k1, k2) of
        (FieldHom, RingHom) => RingHom
      | (RingHom, FieldHom) => RingHom
      | (AlgebraHom, RingHom) => RingHom
      | (RingHom, AlgebraHom) => RingHom
      | (AlgebraHom, ModuleHom) => ModuleHom
      | (ModuleHom, AlgebraHom) => ModuleHom
      | _ => GeneralMap

  fun mapAllOpt (f : 'b -> 'c option) (xs : 'b list) : 'c list option =
    let
      fun go ([], acc) = SOME (List.rev acc)
        | go (y :: ys, acc) =
            case f y of
              NONE => NONE
            | SOME z => go (ys, z :: acc)
    in
      go (xs, [])
    end

  fun composeHom (f : ('a, 'b) hom, g : ('b, 'c) hom) : ('a, 'c) hom = {
    kind = meetKind (#kind f, #kind g),
    map = composeMap (#map f, #map g),
    isInjectiveOpt =
      case (#isInjectiveOpt f, #isInjectiveOpt g) of
        (SOME true, SOME true) => SOME true
      | _ => NONE,
    isSurjectiveOpt =
      case (#isSurjectiveOpt f, #isSurjectiveOpt g) of
        (SOME true, SOME true) => SOME true
      | _ => NONE,
    kernelGensOpt =
      case #isInjectiveOpt g of
        SOME true => #kernelGensOpt f
      | _ => NONE,
    imageGensOpt =
      case #imageGensOpt f of
        NONE => NONE
      | SOME ys => mapAllOpt (#applyOpt (#map g)) ys
  }

  fun invertIso ({forward, backward} : ('a, 'b) iso) : ('b, 'a) iso =
    {forward = backward, backward = forward}

  fun composeIso (i1 : ('a, 'b) iso, i2 : ('b, 'c) iso) : ('a, 'c) iso =
    makeIso
      (composeHom (#forward i1, #forward i2),
       composeHom (#backward i2, #backward i1))

  fun verifyIsoOn (eqA : 'a * 'a -> bool, eqB : 'b * 'b -> bool)
      ({forward, backward} : ('a, 'b) iso, sampleA : 'a list, sampleB : 'b list) : bool =
    let
      val fwdApp = #applyOpt (#map forward)
      val bwdApp = #applyOpt (#map backward)
      val okA =
        List.all
          (fn a =>
            case fwdApp a of
              NONE => false
            | SOME b =>
                case bwdApp b of
                  NONE => false
                | SOME a' => eqA (a', a))
          sampleA
      val okB =
        List.all
          (fn b =>
            case bwdApp b of
              NONE => false
            | SOME a =>
                case fwdApp a of
                  NONE => false
                | SOME b' => eqB (b', b))
          sampleB
    in
      okA andalso okB
    end
end
