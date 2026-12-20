(* Core Common Lisp type specifier engine with Baker/BDD `SUBTYPEP`,
   `TYPEP`, `TYPE-OF`, `COERCE`, `UPGRADED-ARRAY-ELEMENT-TYPE`,
   `UPGRADED-COMPLEX-PART-TYPE`, and `DEFTYPE`/class registries
   (`CL_SUBTYPE`).

   Implements: CL_SUBTYPE *)
structure ClSubtype :> CL_SUBTYPE =
struct
  structure V = ClVal
  structure N = ClNum
  structure E = ClEqual
  structure C = ClControl
  structure A = ClArray

  datatype bound =
      BoundOpen
    | BoundInc of V.cl_val
    | BoundExc of V.cl_val

  datatype class_kind =
      ClassBuiltIn
    | ClassStructure
    | ClassStandard
    | ClassCondition

  datatype type_spec =
      TSAtom of V.cl_val
    | TSAnd of type_spec list
    | TSOr of type_spec list
    | TSNot of type_spec
    | TSMember of V.cl_val list
    | TSEql of V.cl_val
    | TSSatisfies of V.cl_val
    | TSCons of type_spec * type_spec
    | TSNumRange of string * bound * bound
    | TSMod of IntInf.int
    | TSSignedByte of int option
    | TSUnsignedByte of int option
    | TSArray of {simple : bool, elem : type_spec option, dims : int option list option}
    | TSComplex of type_spec option
    | TSFunction of {args : V.cl_val option, ret : type_spec option}
    | TSValues of {req : type_spec list, opt : type_spec list, rest : type_spec option}
    | TSUnknown of V.cl_val

  type deftype_hook = V.cl_val -> V.cl_val option
  type typep_hook = V.cl_val * V.cl_val -> bool option
  type subtypep_hook = V.cl_val * V.cl_val -> (bool * bool) option
  type coerce_hook = V.cl_val * V.cl_val -> V.cl_val option
  type type_of_hook = V.cl_val -> V.cl_val option

  val deftypeHook : deftype_hook ref = ref (fn _ => NONE)
  val typepHook : typep_hook ref = ref (fn _ => NONE)
  val subtypepHook : subtypep_hook ref = ref (fn _ => NONE)
  val coerceHook : coerce_hook ref = ref (fn _ => NONE)
  val typeOfHook : type_of_hook ref = ref (fn _ => NONE)

  (* ---- DEFTYPE and class registries ---- *)

  val deftypeMap : (V.cl_val list -> V.cl_val) IntMap.map ref = ref IntMap.empty

  fun registerDeftype (s : ClSym.sym, expander : V.cl_val list -> V.cl_val) : unit =
    deftypeMap := IntMap.insert (!deftypeMap, ClSym.id s, expander)

  fun unregisterDeftype (s : ClSym.sym) : unit =
    let
      val id = ClSym.id s
    in
      case IntMap.find (!deftypeMap, id) of
        SOME _ => deftypeMap := IntMap.remove (!deftypeMap, id)
      | NONE => ()
    end

  type reg_class_entry = {
    sym : ClSym.sym,
    name : string,
    kind : class_kind,
    supers : string list
  }

  val classReg : reg_class_entry StringMap.map ref = ref StringMap.empty

  fun registerClass ({name, kind, superclasses} : {name : ClSym.sym, kind : class_kind, superclasses : ClSym.sym list}) : unit =
    let
      val nm = ClSym.name name
      val sups = List.map ClSym.name superclasses
    in
      classReg := StringMap.insert (!classReg, nm, {sym = name, name = nm, kind = kind, supers = sups})
    end

  fun clearRegisteredClasses () : unit =
    classReg := StringMap.empty

  (* ---- Symbol and datum helpers ---- *)

  fun symNameOf (v : V.cl_val) : string option =
    case V.resolveSym v of
      SOME s => SOME (ClSym.name s)
    | NONE => NONE

  fun isClSymVal (v : V.cl_val, target : string) : bool =
    case V.resolveSym v of
      SOME s => ClSym.name s = target
    | NONE => false

  fun isStarSym (v : V.cl_val) : bool =
    isClSymVal (v, "*")

  fun isRealNumberVal (v : V.cl_val) : bool =
    N.isReal v

  fun expandDeftype (v0 : V.cl_val) : V.cl_val =
    let
      fun step (v : V.cl_val) : V.cl_val option =
        case !deftypeHook v of
          SOME v' => SOME v'
        | NONE =>
            case V.resolveSym v of
              SOME s =>
                (case IntMap.find (!deftypeMap, ClSym.id s) of
                   SOME f => SOME (f [])
                 | NONE => NONE)
            | NONE =>
                case v of
                  V.Cons (ca, cd) =>
                    (case V.resolveSym (!ca) of
                       SOME s =>
                         (case IntMap.find (!deftypeMap, ClSym.id s) of
                            SOME f =>
                              (case V.listToSml (!cd) of
                                 SOME args => SOME (f args)
                               | NONE => NONE)
                          | NONE => NONE)
                     | NONE => NONE)
                | _ => NONE
      fun loop (v : V.cl_val, depth : int) : V.cl_val =
        if depth > 256 then
          C.error (C.makeSimpleCondition ("PROGRAM-ERROR", "Circular DEFTYPE expansion", [("DATUM", v0)]))
        else
          case step v of
            SOME v' => loop (v', depth + 1)
          | NONE => v
    in
      loop (v0, 0)
    end

  fun parseBound (v : V.cl_val) : bound option =
    if isStarSym v then SOME BoundOpen
    else if isRealNumberVal v then SOME (BoundInc v)
    else
      case v of
        V.Cons (ca, cd) =>
          (case !cd of
             V.Nil => if isRealNumberVal (!ca) then SOME (BoundExc (!ca)) else NONE
           | _ => NONE)
      | _ => NONE

  fun parseDimsSpec (v : V.cl_val) : int option list option option =
    if isStarSym v then SOME NONE
    else
      case v of
        V.Fixnum n =>
          if n >= 0 then SOME (SOME (List.tabulate (n, fn _ => NONE)))
          else NONE
      | V.Bignum _ => NONE
      | V.Nil => SOME (SOME [])
      | V.Cons _ =>
          (case V.listToSml v of
             SOME xs =>
               let
                 fun parseOne [] acc = SOME (SOME (List.rev acc))
                   | parseOne (x :: rest) acc =
                       if isStarSym x then parseOne rest (NONE :: acc)
                       else
                         case x of
                           V.Fixnum n => if n >= 0 then parseOne rest (SOME n :: acc) else NONE
                         | _ => NONE
               in
                 parseOne xs []
               end
           | NONE => NONE)
      | _ => NONE

  fun parseValuesSpec (args : V.cl_val list) : type_spec =
    let
      datatype sec = SecReq | SecOpt | SecRest | SecDone
      fun lp ([], _, req, opt, rest) =
            TSValues {req = List.rev req, opt = List.rev opt, rest = rest}
        | lp (x :: xs, s, req, opt, rest) =
            case symNameOf x of
              SOME "&OPTIONAL" => lp (xs, SecOpt, req, opt, rest)
            | SOME "&REST" => lp (xs, SecRest, req, opt, rest)
            | SOME "&ALLOW-OTHER-KEYS" => lp (xs, SecDone, req, opt, rest)
            | _ =>
                case s of
                  SecReq => lp (xs, SecReq, parseTypeSpec x :: req, opt, rest)
                | SecOpt => lp (xs, SecOpt, req, parseTypeSpec x :: opt, rest)
                | SecRest => lp (xs, SecDone, req, opt, SOME (parseTypeSpec x))
                | SecDone => lp (xs, SecDone, req, opt, rest)
    in
      lp (args, SecReq, [], [], NONE)
    end

  and parseTypeSpec (v0 : V.cl_val) : type_spec =
    let
      val v1 = expandDeftype v0
      val v =
        case v1 of
          V.Clos (V.ClClosInstance r) =>
            let
              val V.ClassWrapper w = !(#wrapper r)
              val clsNm = ClSym.name (#className w)
              val slots = !(#slots r)
            in
              if (clsNm = "CLASS" orelse clsNm = "BUILT-IN-CLASS"
                  orelse clsNm = "STANDARD-CLASS" orelse clsNm = "STRUCTURE-CLASS"
                  orelse clsNm = "FUNCALLABLE-STANDARD-CLASS"
                  orelse clsNm = "CONDITION-CLASS")
                 andalso Array.length slots > 0 then
                let val nameSlot = Array.sub (slots, 0) in
                  case V.resolveSym nameSlot of
                    SOME _ => nameSlot
                  | NONE => v1
                end
              else v1
            end
        | _ => v1
    in
      case V.resolveSym v of
        SOME _ => TSAtom v
      | NONE =>
          case V.listToSml v of
            SOME (head :: args) =>
              (case symNameOf head of
                 SOME "AND" => TSAnd (List.map parseTypeSpec args)
               | SOME "OR" => TSOr (List.map parseTypeSpec args)
               | SOME "NOT" =>
                   (case args of [x] => TSNot (parseTypeSpec x) | _ => TSUnknown v)
               | SOME "MEMBER" => TSMember args
               | SOME "EQL" =>
                   (case args of [x] => TSEql x | _ => TSUnknown v)
               | SOME "SATISFIES" =>
                   (case args of [p] => TSSatisfies p | _ => TSUnknown v)
               | SOME "CONS" =>
                   let
                     val tAtom = TSAtom V.tVal
                     val a =
                       case args of
                         x :: _ => if isStarSym x then tAtom else parseTypeSpec x
                       | [] => tAtom
                     val d =
                       case args of
                         _ :: y :: _ => if isStarSym y then tAtom else parseTypeSpec y
                       | _ => tAtom
                   in
                     case args of
                       [] => TSCons (a, d)
                     | [_] => TSCons (a, d)
                     | [_, _] => TSCons (a, d)
                     | _ => TSUnknown v
                   end
               | SOME "MOD" =>
                   (case args of
                      [x] => (case V.valToIntInf x of SOME z => TSMod z | NONE => TSUnknown v)
                    | _ => TSUnknown v)
               | SOME "SIGNED-BYTE" =>
                   (case args of
                      [] => TSSignedByte NONE
                    | [x] =>
                        if isStarSym x then TSSignedByte NONE
                        else
                          (case V.valToIntInf x of
                             SOME z =>
                               if IntInf.> (z, IntInf.fromInt 0) then
                                 (TSSignedByte (SOME (IntInf.toInt z)) handle Overflow => TSUnknown v)
                               else TSUnknown v
                           | NONE => TSUnknown v)
                    | _ => TSUnknown v)
               | SOME "UNSIGNED-BYTE" =>
                   (case args of
                      [] => TSUnsignedByte NONE
                    | [x] =>
                        if isStarSym x then TSUnsignedByte NONE
                        else
                          (case V.valToIntInf x of
                             SOME z =>
                               if IntInf.> (z, IntInf.fromInt 0) then
                                 (TSUnsignedByte (SOME (IntInf.toInt z)) handle Overflow => TSUnknown v)
                               else TSUnknown v
                           | NONE => TSUnknown v)
                    | _ => TSUnknown v)
               | SOME "COMPLEX" =>
                   (case args of
                      [] => TSComplex NONE
                    | [x] => if isStarSym x then TSComplex NONE else TSComplex (SOME (parseTypeSpec x))
                    | _ => TSUnknown v)
               | SOME "FUNCTION" =>
                   (case args of
                      [] => TSFunction {args = NONE, ret = NONE}
                    | [a] =>
                        TSFunction {
                          args = if isStarSym a then NONE else SOME a,
                          ret = NONE
                        }
                    | [a, r] =>
                        TSFunction {
                          args = if isStarSym a then NONE else SOME a,
                          ret = if isStarSym r then NONE else SOME (parseTypeSpec r)
                        }
                    | _ => TSUnknown v)
               | SOME "VALUES" => parseValuesSpec args
               | SOME nm =>
                   if nm = "INTEGER" orelse nm = "RATIONAL" orelse nm = "REAL"
                      orelse nm = "FLOAT" orelse nm = "SHORT-FLOAT" orelse nm = "SINGLE-FLOAT"
                      orelse nm = "DOUBLE-FLOAT" orelse nm = "LONG-FLOAT" then
                     let
                       val loOpt = case args of a :: _ => parseBound a | [] => SOME BoundOpen
                       val hiOpt = case args of _ :: b :: _ => parseBound b | _ => SOME BoundOpen
                     in
                       case (loOpt, hiOpt, List.length args <= 2) of
                         (SOME lo, SOME hi, true) => TSNumRange (nm, lo, hi)
                       | _ => TSUnknown v
                     end
                   else if nm = "ARRAY" orelse nm = "SIMPLE-ARRAY" then
                     let
                       val el =
                         case args of
                           e :: _ => if isStarSym e then NONE else SOME (parseTypeSpec e)
                         | [] => NONE
                       val dsOpt =
                         case args of
                           _ :: d :: _ => parseDimsSpec d
                         | _ => SOME NONE
                     in
                       case (dsOpt, List.length args <= 2) of
                         (SOME ds, true) => TSArray {simple = nm = "SIMPLE-ARRAY", elem = el, dims = ds}
                       | _ => TSUnknown v
                     end
                   else if nm = "VECTOR" orelse nm = "SIMPLE-VECTOR"
                           orelse nm = "BIT-VECTOR" orelse nm = "SIMPLE-BIT-VECTOR"
                           orelse nm = "STRING" orelse nm = "SIMPLE-STRING"
                           orelse nm = "BASE-STRING" orelse nm = "SIMPLE-BASE-STRING" then
                     let
                       val isSimple =
                         nm = "SIMPLE-VECTOR" orelse nm = "SIMPLE-BIT-VECTOR"
                         orelse nm = "SIMPLE-STRING" orelse nm = "SIMPLE-BASE-STRING"
                       val isStringUnion =
                         nm = "STRING" orelse nm = "SIMPLE-STRING"
                       val fixedElem =
                         if nm = "BIT-VECTOR" orelse nm = "SIMPLE-BIT-VECTOR" then
                           SOME (TSAtom (V.internCl "BIT"))
                         else if nm = "BASE-STRING" orelse nm = "SIMPLE-BASE-STRING" then
                           SOME (TSAtom (V.internCl "CHARACTER"))
                         else if nm = "SIMPLE-VECTOR" then
                           SOME (TSAtom V.tVal)
                         else NONE
                     in
                       if isStringUnion then
                         let
                           fun mkStrUnion szOpt =
                             TSOr [
                               TSArray {simple = isSimple, elem = SOME (TSAtom (V.internCl "CHARACTER")), dims = SOME [szOpt]},
                               TSArray {simple = isSimple, elem = SOME (TSAtom V.Nil), dims = SOME [szOpt]}
                             ]
                         in
                           case args of
                             [] => mkStrUnion NONE
                           | [x] =>
                               if isStarSym x then mkStrUnion NONE
                               else
                                 (case x of
                                    V.Fixnum n =>
                                      if n >= 0 then mkStrUnion (SOME n)
                                      else TSUnknown v
                                  | _ => TSUnknown v)
                           | _ => TSUnknown v
                         end
                       else if Option.isSome fixedElem then
                         case args of
                           [] => TSArray {simple = isSimple, elem = fixedElem, dims = SOME [NONE]}
                         | [x] =>
                             if isStarSym x then
                               TSArray {simple = isSimple, elem = fixedElem, dims = SOME [NONE]}
                             else
                               (case x of
                                  V.Fixnum n =>
                                    if n >= 0 then
                                      TSArray {simple = isSimple, elem = fixedElem, dims = SOME [SOME n]}
                                    else TSUnknown v
                                | _ => TSUnknown v)
                         | _ => TSUnknown v
                       else
                         (* VECTOR [element-type [size]] *)
                         let
                           val el0 =
                             case args of
                               e :: _ => if isStarSym e then NONE else SOME (parseTypeSpec e)
                             | [] => NONE
                           val ds0 =
                             case args of
                               [] => SOME (SOME [NONE])
                             | [_] => SOME (SOME [NONE])
                             | [_, s] =>
                                 if isStarSym s then SOME (SOME [NONE])
                                 else
                                   (case s of
                                      V.Fixnum n => if n >= 0 then SOME (SOME [SOME n]) else NONE
                                    | _ => NONE)
                             | _ => NONE
                         in
                           case ds0 of
                             SOME ds => TSArray {simple = false, elem = el0, dims = ds}
                           | NONE => TSUnknown v
                         end
                     end
                   else TSUnknown v
               | NONE => TSUnknown v)
          | _ => TSUnknown v
    end

  (* ---- IEEE-754 ordinal mapping and exact Rational bounds ---- *)

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z256 : IntInf.int = IntInf.fromInt 256
  val pow2_31 : IntInf.int = IntInf.<< (z1, Word.fromInt 31)
  val pow2_63 : IntInf.int = IntInf.<< (z1, Word.fromInt 63)

  fun bytesToUnsigned (vec : Word8Vector.vector) : IntInf.int =
    Word8Vector.foldl (fn (b, acc) =>
      IntInf.+ (IntInf.* (acc, z256), IntInf.fromInt (Word8.toInt b))) z0 vec

  fun float32Ord (r : real) : IntInf.int option =
    if not (Real.isFinite r) then NONE
    else
      let
        val bytes = BinaryFloat.encodeF32 (Binary.BigEndian, r)
        val u = bytesToUnsigned bytes
        val b0 = Word8.toInt (Word8Vector.sub (bytes, 0))
      in
        if b0 >= 128 then
          let val mag = IntInf.- (u, pow2_31) in
            SOME (if IntInf.compare (mag, z0) = EQUAL then z0 else IntInf.~ mag)
          end
        else SOME u
      end

  fun float64Ord (r : real) : IntInf.int option =
    if not (Real.isFinite r) then NONE
    else
      let
        val bytes = BinaryFloat.encodeF64 (Binary.BigEndian, r)
        val u = bytesToUnsigned bytes
        val b0 = Word8.toInt (Word8Vector.sub (bytes, 0))
      in
        if b0 >= 128 then
          let val mag = IntInf.- (u, pow2_63) in
            SOME (if IntInf.compare (mag, z0) = EQUAL then z0 else IntInf.~ mag)
          end
        else SOME u
      end

  val maxF32Ord : IntInf.int = IntInf.fromInt 2139095039 (* 0x7f7fffff *)
  val minF32Ord : IntInf.int = IntInf.~ maxF32Ord
  val maxF32Rat : Rational.t =
    Rational.make (IntInf.* (IntInf.fromInt 16777215, IntInf.<< (z1, Word.fromInt 104)), z1)
  val minF32Rat : Rational.t = Rational.~ maxF32Rat

  val maxF64Ord : IntInf.int =
    let
      val hi = IntInf.<< (IntInf.fromInt 0x7fefffff, Word.fromInt 32)
      val lo = IntInf.+ (IntInf.<< (IntInf.fromInt 0xffff, Word.fromInt 16), IntInf.fromInt 0xffff)
    in
      IntInf.+ (hi, lo)
    end
  val minF64Ord : IntInf.int = IntInf.~ maxF64Ord
  val maxF64Rat : Rational.t =
    let
      val mant = IntInf.- (IntInf.<< (z1, Word.fromInt 53), z1)
      val scale = IntInf.<< (z1, Word.fromInt 971)
    in
      Rational.make (IntInf.* (mant, scale), z1)
    end
  val minF64Rat : Rational.t = Rational.~ maxF64Rat

  fun valToRatExact (v : V.cl_val) : Rational.t option =
    case v of
      V.Fixnum n => SOME (Rational.fromInt n)
    | V.Bignum z => SOME (Rational.fromIntInf z)
    | V.Rat q => SOME q
    | V.SFloat f => Rational.fromRealExact f
    | V.DFloat f => Rational.fromRealExact f
    | _ => NONE

  fun boundToRat (b : bound) : (Rational.t * bool) option option =
    case b of
      BoundOpen => SOME NONE
    | BoundInc v =>
        (case valToRatExact v of
           SOME q => SOME (SOME (q, true))
         | NONE => NONE)
    | BoundExc v =>
        (case valToRatExact v of
           SOME q => SOME (SOME (q, false))
         | NONE => NONE)

  fun projectRatToIntBounds (loOpt : (Rational.t * bool) option, hiOpt : (Rational.t * bool) option)
      : IntInf.int option * IntInf.int option =
    let
      val loZ =
        case loOpt of
          NONE => NONE
        | SOME (q, true) => SOME (Rational.ceil q)
        | SOME (q, false) => SOME (IntInf.+ (Rational.floor q, z1))
      val hiZ =
        case hiOpt of
          NONE => NONE
        | SOME (q, true) => SOME (Rational.floor q)
        | SOME (q, false) => SOME (IntInf.- (Rational.ceil q, z1))
    in
      (loZ, hiZ)
    end

  fun projectRatToFloatOrdBounds (isSingle : bool,
                                  loOpt : (Rational.t * bool) option,
                                  hiOpt : (Rational.t * bool) option)
      : IntInf.int option * IntInf.int option =
    let
      val minOrd = if isSingle then minF32Ord else minF64Ord
      val maxOrd = if isSingle then maxF32Ord else maxF64Ord
      val minRat = if isSingle then minF32Rat else minF64Rat
      val maxRat = if isSingle then maxF32Rat else maxF64Rat
      fun convReal r = if isSingle then V.realToSingle r else r
      fun ordOf r = if isSingle then float32Ord r else float64Ord r

      val loZ =
        case loOpt of
          NONE => SOME minOrd
        | SOME (q, inc) =>
            if Rational.> (q, maxRat) orelse (q = maxRat andalso not inc) then
              SOME (IntInf.+ (maxOrd, z1))
            else if Rational.< (q, minRat) orelse (q = minRat andalso inc) then
              SOME minOrd
            else
              let
                val r = convReal (Rational.toReal q)
                val re = Option.valOf (Rational.fromRealExact r)
                val oVal = Option.valOf (ordOf r)
                val oAdj =
                  if inc then
                    (if Rational.<= (q, re) then oVal else IntInf.+ (oVal, z1))
                  else
                    (if Rational.< (q, re) then oVal else IntInf.+ (oVal, z1))
              in
                SOME (if IntInf.< (oAdj, minOrd) then minOrd else oAdj)
              end

      val hiZ =
        case hiOpt of
          NONE => SOME maxOrd
        | SOME (q, inc) =>
            if Rational.< (q, minRat) orelse (q = minRat andalso not inc) then
              SOME (IntInf.- (minOrd, z1))
            else if Rational.> (q, maxRat) orelse (q = maxRat andalso inc) then
              SOME maxOrd
            else
              let
                val r = convReal (Rational.toReal q)
                val re = Option.valOf (Rational.fromRealExact r)
                val oVal = Option.valOf (ordOf r)
                val oAdj =
                  if inc then
                    (if Rational.>= (q, re) then oVal else IntInf.- (oVal, z1))
                  else
                    (if Rational.> (q, re) then oVal else IntInf.- (oVal, z1))
              in
                SOME (if IntInf.> (oAdj, maxOrd) then maxOrd else oAdj)
              end
    in
      (loZ, hiZ)
    end

  (* ---- Class and Condition Hierarchy ---- *)

  val condSupersList : (string * string list) list = [
    ("CONDITION", []),
    ("SERIOUS-CONDITION", ["CONDITION"]),
    ("STORAGE-CONDITION", ["SERIOUS-CONDITION"]),
    ("ERROR", ["SERIOUS-CONDITION"]),
    ("CONTROL-ERROR", ["ERROR"]),
    ("PROGRAM-ERROR", ["ERROR"]),
    ("TYPE-ERROR", ["ERROR"]),
    ("CELL-ERROR", ["ERROR"]),
    ("UNBOUND-VARIABLE", ["CELL-ERROR"]),
    ("UNDEFINED-FUNCTION", ["CELL-ERROR"]),
    ("UNBOUND-SLOT", ["CELL-ERROR"]),
    ("ARITHMETIC-ERROR", ["ERROR"]),
    ("DIVISION-BY-ZERO", ["ARITHMETIC-ERROR"]),
    ("FLOATING-POINT-OVERFLOW", ["ARITHMETIC-ERROR"]),
    ("FLOATING-POINT-UNDERFLOW", ["ARITHMETIC-ERROR"]),
    ("FLOATING-POINT-INEXACT", ["ARITHMETIC-ERROR"]),
    ("FLOATING-POINT-INVALID-OPERATION", ["ARITHMETIC-ERROR"]),
    ("FILE-ERROR", ["ERROR"]),
    ("STREAM-ERROR", ["ERROR"]),
    ("END-OF-FILE", ["STREAM-ERROR"]),
    ("PACKAGE-ERROR", ["ERROR"]),
    ("PARSE-ERROR", ["ERROR"]),
    ("READER-ERROR", ["PARSE-ERROR", "STREAM-ERROR"]),
    ("PRINT-NOT-READABLE", ["ERROR"]),
    ("WARNING", ["CONDITION"]),
    ("STYLE-WARNING", ["WARNING"]),
    ("SIMPLE-CONDITION", ["CONDITION"]),
    ("SIMPLE-ERROR", ["ERROR", "SIMPLE-CONDITION"]),
    ("SIMPLE-WARNING", ["WARNING", "SIMPLE-CONDITION"]),
    ("SIMPLE-TYPE-ERROR", ["TYPE-ERROR", "SIMPLE-CONDITION"])
  ]

  val closSupersList : (string * string list) list = [
    ("STANDARD-OBJECT", []),
    ("CLASS", ["STANDARD-OBJECT"]),
    ("BUILT-IN-CLASS", ["CLASS"]),
    ("STRUCTURE-CLASS", ["CLASS"]),
    ("STANDARD-CLASS", ["CLASS"]),
    ("FUNCALLABLE-STANDARD-OBJECT", ["STANDARD-OBJECT"]),
    ("GENERIC-FUNCTION", ["FUNCALLABLE-STANDARD-OBJECT"]),
    ("STANDARD-GENERIC-FUNCTION", ["GENERIC-FUNCTION"]),
    ("METHOD", ["STANDARD-OBJECT"]),
    ("STANDARD-METHOD", ["METHOD"]),
    ("METHOD-COMBINATION", ["STANDARD-OBJECT"]),
    ("SLOT-DEFINITION", ["STANDARD-OBJECT"]),
    ("DIRECT-SLOT-DEFINITION", ["SLOT-DEFINITION"]),
    ("EFFECTIVE-SLOT-DEFINITION", ["SLOT-DEFINITION"])
  ]

  fun findInAssoc (nm : string, xs : (string * 'a) list) : 'a option =
    case List.find (fn (k, _) => k = nm) xs of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun isBuiltInCondName (nm : string) : bool =
    Option.isSome (findInAssoc (nm, condSupersList))

  fun isBuiltInClosName (nm : string) : bool =
    Option.isSome (findInAssoc (nm, closSupersList))

  fun classifyClassAtom (nm : string) : class_kind option =
    case StringMap.find (!classReg, nm) of
      SOME entry => SOME (#kind entry)
    | NONE =>
        if nm = "STRUCTURE-OBJECT" then SOME ClassStructure
        else if isBuiltInCondName nm then SOME ClassCondition
        else if isBuiltInClosName nm then SOME ClassStandard
        else NONE

  fun directSupersOf (nm : string) : string list =
    case StringMap.find (!classReg, nm) of
      SOME entry => #supers entry
    | NONE =>
        case findInAssoc (nm, condSupersList) of
          SOME sups => sups
        | NONE =>
            case findInAssoc (nm, closSupersList) of
              SOME sups => sups
            | NONE => []

  fun isClassSubclass (sub : string, sup : string) : bool =
    if sub = sup then true
    else
      let
        fun bfs ([], _) = false
          | bfs (q :: qs, visited) =
              if List.exists (fn x => x = q) visited then bfs (qs, visited)
              else
                let val parents = directSupersOf q in
                  if List.exists (fn p => p = sup) parents then true
                  else bfs (qs @ parents, q :: visited)
                end
      in
        bfs ([sub], [])
      end

  fun isConditionInstance (v : V.cl_val) : bool =
    C.isConditionStruct v
    orelse
    (case v of
       V.Clos (V.ClClosInstance r) =>
         let val V.ClassWrapper w = !(#wrapper r) in
           isClassSubclass (ClSym.name (#className w), "CONDITION")
         end
     | _ => false)

  fun instanceMatchesClassName (v : V.cl_val, targetNm : string) : bool =
    case v of
      V.Struct (V.ClStruct s) =>
        let
          fun walk (V.ClStructDesc d) =
            let val nm = ClSym.name (#name d) in
              nm = targetNm orelse isClassSubclass (nm, targetNm)
              orelse (case #parent d of SOME p => walk p | NONE => false)
            end
        in
          if C.isConditionStruct v then
            C.condMatchesType (v, V.internCl targetNm)
          else
            targetNm = "STRUCTURE-OBJECT" orelse walk (#desc s)
        end
    | V.Clos (V.ClClosInstance r) =>
        let
          val V.ClassWrapper w = !(#wrapper r)
          val instCls = ClSym.name (#className w)
        in
          if targetNm = "FUNCTION" then Option.isSome (!(#funcallable r))
          else instCls = targetNm orelse isClassSubclass (instCls, targetNm)
        end
    | _ => false

  (* ---- TYPE-OF (CLHS section 4.4) ---- *)

  fun elemTypeSym (V.ElemNil) = V.Nil
    | elemTypeSym (V.ElemBit) = V.internCl "BIT"
    | elemTypeSym (V.ElemU8) = V.smlToList [V.internCl "UNSIGNED-BYTE", V.Fixnum 8]
    | elemTypeSym (V.ElemChar) = V.internCl "CHARACTER"
    | elemTypeSym (V.ElemDFloat) = V.internCl "DOUBLE-FLOAT"
    | elemTypeSym (V.ElemT) = V.tVal

  fun isStdCharCode (c : int) : bool =
    c = 10 orelse (c >= 32 andalso c <= 126)

  fun typeOf (v : V.cl_val) : V.cl_val =
    case !typeOfHook v of
      SOME res => res
    | NONE =>
        case v of
          V.Nil => V.internCl "NULL"
        | V.Fixnum 0 => V.internCl "BIT"
        | V.Fixnum 1 => V.internCl "BIT"
        | V.Fixnum n =>
            if n > 1 then
              V.smlToList [V.internCl "INTEGER", V.Fixnum 0, V.intInfToVal V.fixMax]
            else
              V.internCl "FIXNUM"
        | V.Bignum z =>
            if IntInf.> (z, IntInf.fromInt 0) then
              V.smlToList [V.internCl "INTEGER",
                           V.intInfToVal (IntInf.+ (V.fixMax, IntInf.fromInt 1)),
                           V.internCl "*"]
            else
              V.internCl "BIGNUM"
        | V.Rat _ => V.internCl "RATIO"
        | V.SFloat _ => V.internCl "SINGLE-FLOAT"
        | V.DFloat _ => V.internCl "DOUBLE-FLOAT"
        | V.Complex (re, _) =>
            let
              val partSym =
                case re of
                  V.Fix _ => V.internCl "RATIONAL"
                | V.Big _ => V.internCl "RATIONAL"
                | V.Ratio _ => V.internCl "RATIONAL"
                | V.SingleFloat _ => V.internCl "SINGLE-FLOAT"
                | V.DoubleFloat _ => V.internCl "DOUBLE-FLOAT"
            in
              V.smlToList [V.internCl "COMPLEX", partSym]
            end
        | V.Char c =>
            if isStdCharCode c then V.internCl "STANDARD-CHAR"
            else V.internCl "BASE-CHAR"
        | V.Cons _ => V.internCl "CONS"
        | V.Sym c =>
            let val s = ClSym.cellSym c in
              if ClSym.isT s then V.internCl "BOOLEAN"
              else if ClSym.isKeyword s then V.internCl "KEYWORD"
              else V.internCl "SYMBOL"
            end
        | V.Pkg _ => V.internCl "PACKAGE"
        | V.HashTab _ => V.internCl "HASH-TABLE"
        | V.Pathname (V.ClPathname p) =>
            if #logical p then V.internCl "LOGICAL-PATHNAME"
            else V.internCl "PATHNAME"
        | V.RandomState _ => V.internCl "RANDOM-STATE"
        | V.Readtable _ => V.internCl "READTABLE"
        | V.Restart _ => V.internCl "RESTART"
        | V.Fun _ => V.internCl "COMPILED-FUNCTION"
        | V.Clos (V.ClClosInstance r) =>
            let val V.ClassWrapper w = !(#wrapper r) in
              V.symToVal (#className w)
            end
        | V.Struct (V.ClStruct s) =>
            let val V.ClStructDesc d = #desc s in
              V.symToVal (#name d)
            end
        | V.Stream (V.ClStream s) =>
            (case #backing s of
               V.StreamStdIn => V.internCl "SYNONYM-STREAM"
             | V.StreamStdOut => V.internCl "SYNONYM-STREAM"
             | V.StreamStdErr => V.internCl "SYNONYM-STREAM"
             | V.StreamTextFileIn _ => V.internCl "FILE-STREAM"
             | V.StreamTextFileOut _ => V.internCl "FILE-STREAM"
             | V.StreamBinFileIn _ => V.internCl "FILE-STREAM"
             | V.StreamBinFileOut _ => V.internCl "FILE-STREAM"
             | V.StreamStringIn _ => V.internCl "STRING-STREAM"
             | V.StreamStringOut _ => V.internCl "STRING-STREAM"
             | V.StreamSynonym _ => V.internCl "SYNONYM-STREAM"
             | V.StreamBroadcast _ => V.internCl "BROADCAST-STREAM"
             | V.StreamConcatenated _ => V.internCl "CONCATENATED-STREAM"
             | V.StreamTwoWay _ => V.internCl "TWO-WAY-STREAM"
             | V.StreamEcho _ => V.internCl "ECHO-STREAM"
             | V.StreamGray _ => V.internCl "STREAM")
        | V.Arr (a as V.ClArray r) =>
            let
              val baseSym =
                if A.isSimpleArray a then V.internCl "SIMPLE-ARRAY"
                else V.internCl "ARRAY"
              val dimList = V.smlToList (List.map V.Fixnum (!(#dims r)))
            in
              V.smlToList [baseSym, elemTypeSym (#elemType r), dimList]
            end
        | V.Unbound => V.internCl "NULL"

  (* ---- Forward declaration of BDD subtypep for array/complex upgrading ---- *)

  datatype complex_upgrade =
      CUpgRational
    | CUpgSingleFloat
    | CUpgDoubleFloat
    | CUpgFloat
    | CUpgReal

  (* ---- TYPEP ---- *)

  fun numOkTrue (N.NumOk true) = true
    | numOkTrue _ = false

  fun checkLower (lo : bound, v : V.cl_val) : bool =
    case lo of
      BoundOpen => true
    | BoundInc b => numOkTrue (N.numLe [b, v])
    | BoundExc b => numOkTrue (N.numLt [b, v])

  fun checkUpper (hi : bound, v : V.cl_val) : bool =
    case hi of
      BoundOpen => true
    | BoundInc b => numOkTrue (N.numGe [b, v])
    | BoundExc b => numOkTrue (N.numGt [b, v])

  fun isBuiltinAtomName (nm : string) : bool =
    List.exists (fn x => x = nm) [
      "T", "NIL", "NULL", "BOOLEAN", "SYMBOL", "KEYWORD", "CONS", "LIST", "ATOM",
      "NUMBER", "COMPLEX", "REAL", "RATIONAL", "INTEGER", "FIXNUM", "BIGNUM",
      "RATIO", "BIT", "FLOAT", "SHORT-FLOAT", "SINGLE-FLOAT", "DOUBLE-FLOAT",
      "LONG-FLOAT", "CHARACTER", "BASE-CHAR", "STANDARD-CHAR", "EXTENDED-CHAR",
      "ARRAY", "SIMPLE-ARRAY", "VECTOR", "SIMPLE-VECTOR", "BIT-VECTOR",
      "SIMPLE-BIT-VECTOR", "STRING", "SIMPLE-STRING", "BASE-STRING",
      "SIMPLE-BASE-STRING", "SEQUENCE", "FUNCTION", "COMPILED-FUNCTION",
      "HASH-TABLE", "PACKAGE", "PATHNAME", "LOGICAL-PATHNAME", "RANDOM-STATE",
      "READTABLE", "RESTART", "STREAM", "FILE-STREAM", "STRING-STREAM",
      "SYNONYM-STREAM", "BROADCAST-STREAM", "CONCATENATED-STREAM",
      "TWO-WAY-STREAM", "ECHO-STREAM", "SIGNED-BYTE", "UNSIGNED-BYTE"
    ]

  (* ---- Baker's BDD-backed SUBTYPEP Engine ---- *)

  datatype domain =
      DNull
    | DKeySym
    | DTSym
    | DOtherSym
    | DCons
    | DInt
    | DRatio
    | DSFloat
    | DDFloat
    | DCompRat
    | DCompSF
    | DCompDF
    | DStdChar
    | DBaseCharOther
    | DArr
    | DFunCompiled
    | DFunInterp
    | DHashTab
    | DPkg
    | DPathPhys
    | DPathLog
    | DRandState
    | DReadtable
    | DRestart
    | DStreamFile
    | DStreamStr
    | DStreamSyn
    | DStreamBroad
    | DStreamConcat
    | DStreamTwoWay
    | DStreamEcho
    | DStreamOther
    | DStruct
    | DCond
    | DClos
    | DUnknownObj

  val allDomains : domain list = [
    DNull, DKeySym, DTSym, DOtherSym, DCons,
    DInt, DRatio, DSFloat, DDFloat, DCompRat, DCompSF, DCompDF,
    DStdChar, DBaseCharOther, DArr, DFunCompiled, DFunInterp,
    DHashTab, DPkg, DPathPhys, DPathLog, DRandState, DReadtable, DRestart,
    DStreamFile, DStreamStr, DStreamSyn, DStreamBroad, DStreamConcat,
    DStreamTwoWay, DStreamEcho, DStreamOther,
    DStruct, DCond, DClos, DUnknownObj
  ]

  fun domainOfVal (v : V.cl_val) : domain =
    case v of
      V.Nil => DNull
    | V.Fixnum _ => DInt
    | V.Bignum _ => DInt
    | V.Rat _ => DRatio
    | V.SFloat _ => DSFloat
    | V.DFloat _ => DDFloat
    | V.Complex (re, _) =>
        (case re of
           V.SingleFloat _ => DCompSF
         | V.DoubleFloat _ => DCompDF
         | _ => DCompRat)
    | V.Char c => if isStdCharCode c then DStdChar else DBaseCharOther
    | V.Cons _ => DCons
    | V.Sym cell =>
        let val s = ClSym.cellSym cell in
          if ClSym.isNil s then DNull
          else if ClSym.isT s then DTSym
          else if ClSym.isKeyword s then DKeySym
          else DOtherSym
        end
    | V.Arr _ => DArr
    | V.Fun _ => DFunCompiled
    | V.HashTab _ => DHashTab
    | V.Pkg _ => DPkg
    | V.Pathname (V.ClPathname p) => if #logical p then DPathLog else DPathPhys
    | V.RandomState _ => DRandState
    | V.Readtable _ => DReadtable
    | V.Restart _ => DRestart
    | V.Stream (V.ClStream s) =>
        (case #backing s of
           V.StreamStdIn => DStreamSyn
         | V.StreamStdOut => DStreamSyn
         | V.StreamStdErr => DStreamSyn
         | V.StreamTextFileIn _ => DStreamFile
         | V.StreamTextFileOut _ => DStreamFile
         | V.StreamBinFileIn _ => DStreamFile
         | V.StreamBinFileOut _ => DStreamFile
         | V.StreamStringIn _ => DStreamStr
         | V.StreamStringOut _ => DStreamStr
         | V.StreamSynonym _ => DStreamSyn
         | V.StreamBroadcast _ => DStreamBroad
         | V.StreamConcatenated _ => DStreamConcat
         | V.StreamTwoWay _ => DStreamTwoWay
         | V.StreamEcho _ => DStreamEcho
         | V.StreamGray _ => DStreamOther)
    | V.Struct _ =>
        if isConditionInstance v then DCond else DStruct
    | V.Clos _ =>
        if isConditionInstance v then DCond else DClos
    | V.Unbound => DUnknownObj

  fun atomCoversDomain (nm : string, d : domain) : bool option =
    case (nm, d) of
      ("T", _) => SOME true
    | ("NIL", _) => SOME false
    | ("NULL", DNull) => SOME true
    | ("NULL", _) => SOME false
    | ("BOOLEAN", DNull) => SOME true
    | ("BOOLEAN", DTSym) => SOME true
    | ("BOOLEAN", _) => SOME false
    | ("SYMBOL", DNull) => SOME true
    | ("SYMBOL", DTSym) => SOME true
    | ("SYMBOL", DKeySym) => SOME true
    | ("SYMBOL", DOtherSym) => SOME true
    | ("SYMBOL", _) => SOME false
    | ("KEYWORD", DKeySym) => SOME true
    | ("KEYWORD", _) => SOME false
    | ("CONS", DCons) => SOME true
    | ("CONS", _) => SOME false
    | ("LIST", DNull) => SOME true
    | ("LIST", DCons) => SOME true
    | ("LIST", _) => SOME false
    | ("ATOM", DCons) => SOME false
    | ("ATOM", _) => SOME true
    | ("NUMBER", DInt) => SOME true
    | ("NUMBER", DRatio) => SOME true
    | ("NUMBER", DSFloat) => SOME true
    | ("NUMBER", DDFloat) => SOME true
    | ("NUMBER", DCompRat) => SOME true
    | ("NUMBER", DCompSF) => SOME true
    | ("NUMBER", DCompDF) => SOME true
    | ("NUMBER", _) => SOME false
    | ("COMPLEX", DCompRat) => SOME true
    | ("COMPLEX", DCompSF) => SOME true
    | ("COMPLEX", DCompDF) => SOME true
    | ("COMPLEX", _) => SOME false
    | ("REAL", DInt) => SOME true
    | ("REAL", DRatio) => SOME true
    | ("REAL", DSFloat) => SOME true
    | ("REAL", DDFloat) => SOME true
    | ("REAL", _) => SOME false
    | ("RATIONAL", DInt) => SOME true
    | ("RATIONAL", DRatio) => SOME true
    | ("RATIONAL", _) => SOME false
    | ("INTEGER", DInt) => SOME true
    | ("INTEGER", _) => SOME false
    | ("FIXNUM", DInt) => NONE
    | ("FIXNUM", _) => SOME false
    | ("BIGNUM", DInt) => NONE
    | ("BIGNUM", _) => SOME false
    | ("BIT", DInt) => NONE
    | ("BIT", _) => SOME false
    | ("SIGNED-BYTE", DInt) => SOME true
    | ("SIGNED-BYTE", _) => SOME false
    | ("UNSIGNED-BYTE", DInt) => NONE
    | ("UNSIGNED-BYTE", _) => SOME false
    | ("RATIO", DRatio) => SOME true
    | ("RATIO", _) => SOME false
    | ("FLOAT", DSFloat) => SOME true
    | ("FLOAT", DDFloat) => SOME true
    | ("FLOAT", _) => SOME false
    | ("SHORT-FLOAT", DSFloat) => SOME true
    | ("SHORT-FLOAT", _) => SOME false
    | ("SINGLE-FLOAT", DSFloat) => SOME true
    | ("SINGLE-FLOAT", _) => SOME false
    | ("DOUBLE-FLOAT", DDFloat) => SOME true
    | ("DOUBLE-FLOAT", _) => SOME false
    | ("LONG-FLOAT", DDFloat) => SOME true
    | ("LONG-FLOAT", _) => SOME false
    | ("CHARACTER", DStdChar) => SOME true
    | ("CHARACTER", DBaseCharOther) => SOME true
    | ("CHARACTER", _) => SOME false
    | ("BASE-CHAR", DStdChar) => SOME true
    | ("BASE-CHAR", DBaseCharOther) => SOME true
    | ("BASE-CHAR", _) => SOME false
    | ("STANDARD-CHAR", DStdChar) => SOME true
    | ("STANDARD-CHAR", _) => SOME false
    | ("EXTENDED-CHAR", _) => SOME false
    | ("ARRAY", DArr) => SOME true
    | ("ARRAY", _) => SOME false
    | ("SIMPLE-ARRAY", DArr) => NONE
    | ("SIMPLE-ARRAY", _) => SOME false
    | ("VECTOR", DArr) => NONE
    | ("VECTOR", _) => SOME false
    | ("SIMPLE-VECTOR", DArr) => NONE
    | ("SIMPLE-VECTOR", _) => SOME false
    | ("BIT-VECTOR", DArr) => NONE
    | ("BIT-VECTOR", _) => SOME false
    | ("SIMPLE-BIT-VECTOR", DArr) => NONE
    | ("SIMPLE-BIT-VECTOR", _) => SOME false
    | ("STRING", DArr) => NONE
    | ("STRING", _) => SOME false
    | ("SIMPLE-STRING", DArr) => NONE
    | ("SIMPLE-STRING", _) => SOME false
    | ("BASE-STRING", DArr) => NONE
    | ("BASE-STRING", _) => SOME false
    | ("SIMPLE-BASE-STRING", DArr) => NONE
    | ("SIMPLE-BASE-STRING", _) => SOME false
    | ("SEQUENCE", DNull) => SOME true
    | ("SEQUENCE", DCons) => SOME true
    | ("SEQUENCE", DArr) => NONE
    | ("SEQUENCE", _) => SOME false
    | ("FUNCTION", DFunCompiled) => SOME true
    | ("FUNCTION", DFunInterp) => SOME true
    | ("FUNCTION", DClos) => NONE
    | ("FUNCTION", _) => SOME false
    | ("COMPILED-FUNCTION", DFunCompiled) => SOME true
    | ("COMPILED-FUNCTION", _) => SOME false
    | ("HASH-TABLE", DHashTab) => SOME true
    | ("HASH-TABLE", _) => SOME false
    | ("PACKAGE", DPkg) => SOME true
    | ("PACKAGE", _) => SOME false
    | ("PATHNAME", DPathPhys) => SOME true
    | ("PATHNAME", DPathLog) => SOME true
    | ("PATHNAME", _) => SOME false
    | ("LOGICAL-PATHNAME", DPathLog) => SOME true
    | ("LOGICAL-PATHNAME", _) => SOME false
    | ("RANDOM-STATE", DRandState) => SOME true
    | ("RANDOM-STATE", _) => SOME false
    | ("READTABLE", DReadtable) => SOME true
    | ("READTABLE", _) => SOME false
    | ("RESTART", DRestart) => SOME true
    | ("RESTART", _) => SOME false
    | ("STREAM", DStreamFile) => SOME true
    | ("STREAM", DStreamStr) => SOME true
    | ("STREAM", DStreamSyn) => SOME true
    | ("STREAM", DStreamBroad) => SOME true
    | ("STREAM", DStreamConcat) => SOME true
    | ("STREAM", DStreamTwoWay) => SOME true
    | ("STREAM", DStreamEcho) => SOME true
    | ("STREAM", DStreamOther) => SOME true
    | ("STREAM", _) => SOME false
    | ("FILE-STREAM", DStreamFile) => SOME true
    | ("FILE-STREAM", _) => SOME false
    | ("STRING-STREAM", DStreamStr) => SOME true
    | ("STRING-STREAM", _) => SOME false
    | ("SYNONYM-STREAM", DStreamSyn) => SOME true
    | ("SYNONYM-STREAM", _) => SOME false
    | ("BROADCAST-STREAM", DStreamBroad) => SOME true
    | ("BROADCAST-STREAM", _) => SOME false
    | ("CONCATENATED-STREAM", DStreamConcat) => SOME true
    | ("CONCATENATED-STREAM", _) => SOME false
    | ("TWO-WAY-STREAM", DStreamTwoWay) => SOME true
    | ("TWO-WAY-STREAM", _) => SOME false
    | ("ECHO-STREAM", DStreamEcho) => SOME true
    | ("ECHO-STREAM", _) => SOME false
    | ("STRUCTURE-OBJECT", DStruct) => SOME true
    | ("STRUCTURE-OBJECT", _) => SOME false
    | ("CONDITION", DCond) => SOME true
    | ("CONDITION", _) => SOME false
    | ("STANDARD-OBJECT", DClos) => SOME true
    | ("STANDARD-OBJECT", _) => SOME false
    | _ =>
        case classifyClassAtom nm of
          SOME ClassStructure => if d = DStruct then NONE else SOME false
        | SOME ClassCondition => if d = DCond then NONE else SOME false
        | SOME ClassStandard => if d = DClos then NONE else SOME false
        | SOME ClassBuiltIn => NONE
        | NONE => NONE

  (* Build a BDD for predicates indexed 0..K-1 using binary tree splitting *)
  fun buildCellBdd (mgr : Bdd.manager, bitVars : int vector, kCount : int, pred : int -> bool) : Bdd.node =
    let
      val numBits = Vector.length bitVars
      fun go (lo : int, bitIdx : int) : Bdd.node =
        if lo >= kCount then Bdd.zero mgr
        else if bitIdx < 0 then
          if pred lo then Bdd.one mgr else Bdd.zero mgr
        else
          let
            val half = IntInf.toInt (IntInf.<< (z1, Word.fromInt bitIdx))
            val mid = lo + half
            val loNode = go (lo, bitIdx - 1)
            val bv = Bdd.var (mgr, Vector.sub (bitVars, bitIdx))
          in
            if mid >= kCount then
              Bdd.ite (mgr, bv, Bdd.zero mgr, loNode)
            else
              let val hiNode = go (mid, bitIdx - 1) in
                Bdd.ite (mgr, bv, hiNode, loNode)
              end
          end
    in
      if kCount <= 0 then Bdd.zero mgr
      else go (0, numBits - 1)
    end

  fun bitsNeeded (k : int) : int =
    let
      fun lp (p, b) = if p >= k then b else lp (p * 2, b + 1)
    in
      if k <= 1 then 0 else lp (1, 0)
    end

  fun boundEq (BoundOpen, BoundOpen) = true
    | boundEq (BoundInc a, BoundInc b) = E.eql (a, b)
    | boundEq (BoundExc a, BoundExc b) = E.eql (a, b)
    | boundEq _ = false

  fun optEq _ (NONE, NONE) = true
    | optEq eq (SOME a, SOME b) = eq (a, b)
    | optEq _ _ = false

  fun listEq _ ([], []) = true
    | listEq eq (x :: xs, y :: ys) = eq (x, y) andalso listEq eq (xs, ys)
    | listEq _ _ = false

  fun typeSpecEq (a : type_spec, b : type_spec) : bool =
    case (a, b) of
      (TSAtom x, TSAtom y) => E.eq (x, y)
    | (TSAnd xs, TSAnd ys) => listEq typeSpecEq (xs, ys)
    | (TSOr xs, TSOr ys) => listEq typeSpecEq (xs, ys)
    | (TSNot x, TSNot y) => typeSpecEq (x, y)
    | (TSMember xs, TSMember ys) => listEq E.eql (xs, ys)
    | (TSEql x, TSEql y) => E.eql (x, y)
    | (TSSatisfies x, TSSatisfies y) => E.eql (x, y)
    | (TSCons (a1, d1), TSCons (a2, d2)) => typeSpecEq (a1, a2) andalso typeSpecEq (d1, d2)
    | (TSNumRange (n1, l1, h1), TSNumRange (n2, l2, h2)) =>
        n1 = n2 andalso boundEq (l1, l2) andalso boundEq (h1, h2)
    | (TSMod m1, TSMod m2) => IntInf.compare (m1, m2) = EQUAL
    | (TSSignedByte a1, TSSignedByte a2) => a1 = a2
    | (TSUnsignedByte a1, TSUnsignedByte a2) => a1 = a2
    | (TSArray r1, TSArray r2) =>
        #simple r1 = #simple r2
        andalso optEq typeSpecEq (#elem r1, #elem r2)
        andalso optEq (listEq (op=)) (#dims r1, #dims r2)
    | (TSComplex p1, TSComplex p2) => optEq typeSpecEq (p1, p2)
    | (TSFunction f1, TSFunction f2) =>
        optEq E.equal (#args f1, #args f2) andalso optEq typeSpecEq (#ret f1, #ret f2)
    | (TSValues v1, TSValues v2) =>
        listEq typeSpecEq (#req v1, #req v2)
        andalso listEq typeSpecEq (#opt v1, #opt v2)
        andalso optEq typeSpecEq (#rest v1, #rest v2)
    | (TSUnknown x, TSUnknown y) => E.eql (x, y)
    | _ => false

  fun consPairEq ((a1, d1) : type_spec * type_spec, (a2, d2) : type_spec * type_spec) : bool =
    typeSpecEq (a1, a2) andalso typeSpecEq (d1, d2)

  fun dedupEql ([] : V.cl_val list) : V.cl_val list = []
    | dedupEql (x :: xs) =
        x :: dedupEql (List.filter (fn y => not (E.eql (x, y))) xs)

  fun sortUniqueIntInf (xs : IntInf.int list) : IntInf.int list =
    ListSort.sortUnique IntInf.compare xs

  fun sortUniqueInts (xs : int list) : int list =
    ListSort.sortUnique Int.compare xs

  fun sortUniqueRats (xs : Rational.t list) : Rational.t list =
    ListSort.sortUnique Rational.compare xs

  fun sortUniqueStrs (xs : string list) : string list =
    ListSort.sortUnique String.compare xs

  datatype bdd_check =
      CheckEmpty      (* definitely empty -> subtype holds (true, true) *)
    | CheckWitness    (* definitely non-empty -> not subtype (false, true) *)
    | CheckUncertain  (* cannot prove empty or witness -> (false, false) *)

  fun combineChecks (checks : bdd_check list) : bool * bool =
    if List.exists (fn c => c = CheckWitness) checks then (false, true)
    else if List.exists (fn c => c = CheckUncertain) checks then (false, false)
    else (true, true)

  (* Main mutually recursive Baker/BDD SUBTYPEP + Upgrade + TYPEP *)
  fun subtypepSpecs (ts1 : type_spec, ts2 : type_spec) : bool * bool =
    case (ts1, ts2) of
      (TSValues v1, TSValues v2) => subtypepValues (v1, v2)
    | (TSValues _, _) => (false, true)
    | (_, TSValues _) => (false, true)
    | _ =>
        let
          (* Collect features across ts1 and ts2 *)
          val memAcc : V.cl_val list ref = ref []
          val intCutsAcc : IntInf.int list ref = ref []
          val ratCutsAcc : Rational.t list ref = ref []
          val sfCutsAcc : IntInf.int list ref = ref []
          val dfCutsAcc : IntInf.int list ref = ref []
          val arrNeedSimple : bool ref = ref false
          val arrRanksAcc : int list ref = ref []
          val arrAxisAcc : (int * int * int) list ref = ref [] (* rank, axis, size *)
          val arrElemsAcc : V.cl_array_elem_type list ref = ref []
          val structSymsAcc : string list ref = ref []
          val condSymsAcc : string list ref = ref []
          val closSymsAcc : string list ref = ref []
          val satAcc : V.cl_val list ref = ref []
          val unkAcc : string list ref = ref []
          val funSpecsAcc : type_spec list ref = ref []
          val consSpecsAcc : (type_spec * type_spec) list ref = ref []

          fun addIntRange (loOpt : IntInf.int option, hiOpt : IntInf.int option) : unit =
            (case loOpt of SOME lo => intCutsAcc := lo :: !intCutsAcc | NONE => ();
             case hiOpt of SOME hi => intCutsAcc := IntInf.+ (hi, z1) :: !intCutsAcc | NONE => ())

          fun addSfOrdRange (loOpt : IntInf.int option, hiOpt : IntInf.int option) : unit =
            (case loOpt of SOME lo => sfCutsAcc := lo :: !sfCutsAcc | NONE => ();
             case hiOpt of SOME hi => sfCutsAcc := IntInf.+ (hi, z1) :: !sfCutsAcc | NONE => ())

          fun addDfOrdRange (loOpt : IntInf.int option, hiOpt : IntInf.int option) : unit =
            (case loOpt of SOME lo => dfCutsAcc := lo :: !dfCutsAcc | NONE => ();
             case hiOpt of SOME hi => dfCutsAcc := IntInf.+ (hi, z1) :: !dfCutsAcc | NONE => ())

          fun addMemberVal (v : V.cl_val) : unit =
            (memAcc := v :: !memAcc;
             case v of
               V.Fixnum n =>
                 let val z = IntInf.fromInt n in
                   intCutsAcc := z :: IntInf.+ (z, z1) :: !intCutsAcc
                 end
             | V.Bignum z =>
                 intCutsAcc := z :: IntInf.+ (z, z1) :: !intCutsAcc
             | V.Rat q =>
                 ratCutsAcc := q :: !ratCutsAcc
             | V.SFloat f =>
                 (case float32Ord f of
                    SOME oVal => sfCutsAcc := oVal :: IntInf.+ (oVal, z1) :: !sfCutsAcc
                  | NONE => ())
             | V.DFloat f =>
                 (case float64Ord f of
                    SOME oVal => dfCutsAcc := oVal :: IntInf.+ (oVal, z1) :: !dfCutsAcc
                  | NONE => ())
             | V.Struct (V.ClStruct s) =>
                 let
                   val V.ClStructDesc d = #desc s
                   val nm = ClSym.name (#name d)
                 in
                   if isConditionInstance v then condSymsAcc := nm :: !condSymsAcc
                   else structSymsAcc := nm :: !structSymsAcc
                 end
             | V.Clos (V.ClClosInstance r) =>
                 let
                   val V.ClassWrapper w = !(#wrapper r)
                   val nm = ClSym.name (#className w)
                 in
                   if isConditionInstance v then condSymsAcc := nm :: !condSymsAcc
                   else closSymsAcc := nm :: !closSymsAcc
                 end
             | _ => ())

          fun addSat (p : V.cl_val) : unit =
            if List.exists (fn x => E.eql (x, p)) (!satAcc) then ()
            else satAcc := p :: !satAcc

          fun addUnk (nm : string) : unit =
            if List.exists (fn x => x = nm) (!unkAcc) then ()
            else unkAcc := nm :: !unkAcc

          fun collect (ts : type_spec) : unit =
            case ts of
              TSAtom symVal =>
                (case symNameOf symVal of
                   SOME "FIXNUM" => addIntRange (SOME V.fixMin, SOME V.fixMax)
                 | SOME "BIGNUM" => addIntRange (SOME V.fixMin, SOME V.fixMax)
                 | SOME "BIT" => addIntRange (SOME z0, SOME z1)
                 | SOME "UNSIGNED-BYTE" => addIntRange (SOME z0, NONE)
                 | SOME "SIMPLE-ARRAY" => arrNeedSimple := true
                 | SOME "SIMPLE-VECTOR" =>
                     (arrNeedSimple := true;
                      arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemT :: !arrElemsAcc)
                 | SOME "VECTOR" => arrRanksAcc := 1 :: !arrRanksAcc
                 | SOME "BIT-VECTOR" =>
                     (arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemBit :: !arrElemsAcc)
                 | SOME "SIMPLE-BIT-VECTOR" =>
                     (arrNeedSimple := true;
                      arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemBit :: !arrElemsAcc)
                 | SOME "STRING" =>
                     (arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemChar :: V.ElemNil :: !arrElemsAcc)
                 | SOME "BASE-STRING" =>
                     (arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemChar :: !arrElemsAcc)
                 | SOME "SIMPLE-STRING" =>
                     (arrNeedSimple := true;
                      arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemChar :: V.ElemNil :: !arrElemsAcc)
                 | SOME "SIMPLE-BASE-STRING" =>
                     (arrNeedSimple := true;
                      arrRanksAcc := 1 :: !arrRanksAcc;
                      arrElemsAcc := V.ElemChar :: !arrElemsAcc)
                 | SOME "SEQUENCE" => arrRanksAcc := 1 :: !arrRanksAcc
                 | SOME nm =>
                     if isBuiltinAtomName nm then ()
                     else
                       (case classifyClassAtom nm of
                          SOME ClassStructure => structSymsAcc := nm :: !structSymsAcc
                        | SOME ClassCondition => condSymsAcc := nm :: !condSymsAcc
                        | SOME ClassStandard => closSymsAcc := nm :: !closSymsAcc
                        | SOME ClassBuiltIn => ()
                        | NONE => addUnk nm)
                 | NONE => addUnk "<non-sym>")
            | TSAnd xs => List.app collect xs
            | TSOr xs => List.app collect xs
            | TSNot x => collect x
            | TSMember xs => List.app addMemberVal xs
            | TSEql x => addMemberVal x
            | TSSatisfies p => addSat p
            | TSCons (a, d) => consSpecsAcc := (a, d) :: !consSpecsAcc
            | TSNumRange (nm, lo, hi) =>
                (case (boundToRat lo, boundToRat hi) of
                   (SOME loR, SOME hiR) =>
                     let
                       val isIntLike = nm = "INTEGER" orelse nm = "RATIONAL" orelse nm = "REAL"
                       val isRatLike = nm = "RATIONAL" orelse nm = "REAL"
                       val isSfLike = nm = "SHORT-FLOAT" orelse nm = "SINGLE-FLOAT" orelse nm = "FLOAT" orelse nm = "REAL"
                       val isDfLike = nm = "DOUBLE-FLOAT" orelse nm = "LONG-FLOAT" orelse nm = "FLOAT" orelse nm = "REAL"
                     in
                       if isIntLike then
                         let val (izLo, izHi) = projectRatToIntBounds (loR, hiR) in
                           addIntRange (izLo, izHi)
                         end
                       else ();
                       if isRatLike then
                         (case loR of SOME (q, _) => ratCutsAcc := q :: !ratCutsAcc | NONE => ();
                          case hiR of SOME (q, _) => ratCutsAcc := q :: !ratCutsAcc | NONE => ())
                       else ();
                       if isSfLike then
                         let val (sLo, sHi) = projectRatToFloatOrdBounds (true, loR, hiR) in
                           addSfOrdRange (sLo, sHi)
                         end
                       else ();
                       if isDfLike then
                         let val (dLo, dHi) = projectRatToFloatOrdBounds (false, loR, hiR) in
                           addDfOrdRange (dLo, dHi)
                         end
                       else ()
                     end
                 | _ => addUnk ("NUMRANGE:" ^ nm))
            | TSMod n =>
                if IntInf.> (n, z0) then
                  addIntRange (SOME z0, SOME (IntInf.- (n, z1)))
                else ()
            | TSSignedByte NONE => ()
            | TSSignedByte (SOME bits) =>
                if bits > 0 andalso bits <= 4096 then
                  let val lim = IntInf.<< (z1, Word.fromInt (bits - 1)) in
                    addIntRange (SOME (IntInf.~ lim), SOME (IntInf.- (lim, z1)))
                  end
                else if bits > 4096 then addUnk ("SIGNED-BYTE:" ^ Int.toString bits)
                else ()
            | TSUnsignedByte NONE => addIntRange (SOME z0, NONE)
            | TSUnsignedByte (SOME bits) =>
                if bits > 0 andalso bits <= 4096 then
                  let val lim = IntInf.<< (z1, Word.fromInt bits) in
                    addIntRange (SOME z0, SOME (IntInf.- (lim, z1)))
                  end
                else if bits > 4096 then addUnk ("UNSIGNED-BYTE:" ^ Int.toString bits)
                else ()
            | TSArray {simple, elem, dims} =>
                (if simple then arrNeedSimple := true else ();
                 (case elem of
                    SOME e => arrElemsAcc := upgradeElemSpec e :: !arrElemsAcc
                  | NONE => ());
                 case dims of
                   NONE => ()
                 | SOME ds =>
                       let
                         val r = List.length ds
                         fun addAxes (_, []) = ()
                           | addAxes (i, dOpt :: rest) =
                               (case dOpt of
                                  SOME sz => arrAxisAcc := (r, i, sz) :: !arrAxisAcc
                                | NONE => ();
                                addAxes (i + 1, rest))
                       in
                         arrRanksAcc := r :: !arrRanksAcc;
                         addAxes (0, ds)
                       end)
            | TSComplex _ => ()
            | TSFunction {args, ret} =>
                if Option.isSome args orelse Option.isSome ret then
                  funSpecsAcc := ts :: !funSpecsAcc
                else ()
            | TSValues _ => ()
            | TSUnknown raw =>
                addUnk ("UNK:" ^ Int.toString (V.objId raw))

          val () = collect ts1
          val () = collect ts2

          val memberVals = dedupEql (!memAcc)
          val satList = !satAcc
          val unkList = sortUniqueStrs (!unkAcc)
          val consSpecs = !consSpecsAcc
          val funSpecs = !funSpecsAcc

          fun satIndex (p : V.cl_val) : int =
            let
              fun lp (_, []) = ~1
                | lp (i, x :: xs) = if E.eql (x, p) then i else lp (i + 1, xs)
            in
              lp (0, satList)
            end

          fun unkIndex (nm : string) : int =
            let
              fun lp (_, []) = ~1
                | lp (i, x :: xs) = if x = nm then i else lp (i + 1, xs)
            in
              lp (0, unkList)
            end

          fun funSpecIndex (ts : type_spec) : int =
            let
              fun lp (_, []) = ~1
                | lp (i, x :: xs) = if typeSpecEq (x, ts) then i else lp (i + 1, xs)
            in
              lp (0, funSpecs)
            end

          (* Evaluate common boolean/uncertain nodes; domain-specific leaf callback handles domain atoms *)
          fun evalInBdd (mgr : Bdd.manager,
                         uOffset : int,
                         dom : domain,
                         leafEval : type_spec -> Bdd.node,
                         ts : type_spec) : Bdd.node =
            let
              val numSats = List.length satList
              fun uSatVar i = Bdd.var (mgr, uOffset + i)
              fun uUnkVar i = Bdd.var (mgr, uOffset + numSats + i)
              fun go t =
                case t of
                  TSAnd xs =>
                    List.foldl (fn (sub, acc) => Bdd.conj (mgr, acc, go sub)) (Bdd.one mgr) xs
                | TSOr xs =>
                    List.foldl (fn (sub, acc) => Bdd.disj (mgr, acc, go sub)) (Bdd.zero mgr) xs
                | TSNot sub =>
                    Bdd.neg (mgr, go sub)
                | TSSatisfies p => uSatVar (satIndex p)
                | TSUnknown raw =>
                    (case symNameOf raw of
                       SOME nm => uUnkVar (unkIndex nm)
                     | NONE => uUnkVar (unkIndex ("UNK:" ^ Int.toString (V.objId raw))))
                | TSAtom symVal =>
                    (case symNameOf symVal of
                       SOME nm =>
                         (case atomCoversDomain (nm, dom) of
                            SOME true => Bdd.one mgr
                          | SOME false => Bdd.zero mgr
                          | NONE =>
                              if isBuiltinAtomName nm orelse Option.isSome (classifyClassAtom nm) then
                                leafEval t
                              else uUnkVar (unkIndex nm))
                     | NONE => uUnkVar (unkIndex "<non-sym>"))
                | _ => leafEval t
            in
              go ts
            end

          fun makeUVars (base : int) : int list =
            let val n = List.length satList + List.length unkList in
              List.tabulate (n, fn i => base + i)
            end

          fun solveDiffBdd (mgr : Bdd.manager, uVars : int list, valid : Bdd.node, phi1 : Bdd.node, phi2 : Bdd.node) : bdd_check =
            let
              val diff = Bdd.conj (mgr, valid, Bdd.conj (mgr, phi1, Bdd.neg (mgr, phi2)))
            in
              if Bdd.isZero (mgr, diff) then CheckEmpty
              else
                let val defWitness = Bdd.forall (mgr, uVars, diff) in
                  if not (Bdd.isZero (mgr, defWitness)) then CheckWitness
                  else CheckUncertain
                end
            end

          (* Check a single concrete member value v across ts1, ts2 *)
          fun checkMemberVal (v : V.cl_val) : bdd_check =
            let
              val mgr = Bdd.create ()
              val uVars = makeUVars 0
              val extraUVars : int list ref = ref []
              val nextExtra = ref (List.length uVars)
              fun freshExtra () =
                let val x = !nextExtra in
                  nextExtra := x + 1;
                  extraUVars := x :: !extraUVars;
                  Bdd.var (mgr, x)
                end
              fun valInType (x : V.cl_val, t : type_spec) : Bdd.node =
                case t of
                  TSAnd xs =>
                    List.foldl (fn (sub, acc) => Bdd.conj (mgr, acc, valInType (x, sub))) (Bdd.one mgr) xs
                | TSOr xs =>
                    List.foldl (fn (sub, acc) => Bdd.disj (mgr, acc, valInType (x, sub))) (Bdd.zero mgr) xs
                | TSNot sub => Bdd.neg (mgr, valInType (x, sub))
                | TSSatisfies p => Bdd.var (mgr, satIndex p)
                | TSUnknown raw =>
                    (case symNameOf raw of
                       SOME nm => Bdd.var (mgr, List.length satList + unkIndex nm)
                     | NONE => Bdd.var (mgr, List.length satList + unkIndex ("UNK:" ^ Int.toString (V.objId raw))))
                | TSAtom symVal =>
                    (case symNameOf symVal of
                       SOME nm =>
                         if isBuiltinAtomName nm orelse Option.isSome (classifyClassAtom nm) then
                           if checkTypeSpec (x, t) then Bdd.one mgr else Bdd.zero mgr
                         else Bdd.var (mgr, List.length satList + unkIndex nm)
                     | NONE => freshExtra ())
                | TSCons (ta, td) =>
                    (case x of
                       V.Cons (ca, cd) =>
                         Bdd.conj (mgr, valInType (!ca, ta), valInType (!cd, td))
                     | _ => Bdd.zero mgr)
                | TSFunction {args, ret} =>
                    (case x of
                       V.Fun _ =>
                         if Option.isSome args orelse Option.isSome ret then freshExtra ()
                         else Bdd.one mgr
                     | V.Clos (V.ClClosInstance r) =>
                         if Option.isSome (!(#funcallable r)) then
                           if Option.isSome args orelse Option.isSome ret then freshExtra ()
                           else Bdd.one mgr
                         else Bdd.zero mgr
                     | _ => Bdd.zero mgr)
                | _ => if checkTypeSpec (x, t) then Bdd.one mgr else Bdd.zero mgr

              val phi1 = valInType (v, ts1)
              val phi2 = valInType (v, ts2)
              val allU = uVars @ (!extraUVars)
            in
              solveDiffBdd (mgr, allU, Bdd.one mgr, phi1, phi2)
            end

          (* ---- Domain evaluators ---- *)

          (* 1. Single-cell non-enumerated domains (e.g. DNull, DTSym, DHashTab, etc.) *)
          fun checkSimpleSingletonDomain (dom : domain, extraLeaf : type_spec -> bool) : bdd_check =
            let
              val mgr = Bdd.create ()
              val uVars = makeUVars 0
              fun leaf t =
                case t of
                  TSMember _ => Bdd.zero mgr
                | TSEql _ => Bdd.zero mgr
                | _ => if extraLeaf t then Bdd.one mgr else Bdd.zero mgr
              val phi1 = evalInBdd (mgr, 0, dom, leaf, ts1)
              val phi2 = evalInBdd (mgr, 0, dom, leaf, ts2)
            in
              solveDiffBdd (mgr, uVars, Bdd.one mgr, phi1, phi2)
            end

          (* 2. Residual-plus-infinite domain (e.g. DKeySym, DOtherSym, DBaseCharOther, DStream*, etc.) *)
          fun checkInfiniteResidualDomain (dom : domain) : bdd_check =
            checkSimpleSingletonDomain (dom, fn _ => false)

          (* 3. DStdChar: 96 standard chars; residual is non-empty unless all 96 are in memberVals *)
          fun checkStdCharDomain () : bdd_check =
            let
              val stdMemCount =
                List.length (List.filter (fn v =>
                  case v of V.Char c => isStdCharCode c | _ => false) memberVals)
            in
              if stdMemCount >= 96 then CheckEmpty
              else checkInfiniteResidualDomain DStdChar
            end

          (* 4. Integer intervals on DInt (covering Z) *)
          fun checkIntDomain () : bdd_check =
            let
              val cuts = sortUniqueIntInf (!intCutsAcc)
              (* Partition Z into: (-inf, c0-1], [c0, c1-1], ..., [cm, +inf) *)
              datatype int_cell =
                  ICBelow of IntInf.int
                | ICClosed of IntInf.int * IntInf.int
                | ICAbove of IntInf.int
                | ICAll
              val cells : int_cell list =
                case cuts of
                  [] => [ICAll]
                | c0 :: rest =>
                    let
                      fun build (_, []) acc = List.rev acc
                        | build (prev, x :: xs) acc =
                            build (x, xs) (ICClosed (prev, IntInf.- (x, z1)) :: acc)
                      val mids = build (c0, rest) []
                      val lastC = case List.rev cuts of h :: _ => h | [] => c0
                    in
                      ICBelow (IntInf.- (c0, z1)) :: mids @ [ICAbove lastC]
                    end
              val cellVec = Vector.fromList cells
              val kCount = Vector.length cellVec
              val numBits = bitsNeeded kCount
              val mgr = Bdd.create ()
              val bitVars = Vector.tabulate (numBits, fn i => i)
              val uVars = makeUVars numBits

              fun cellInClosedRange (cell : int_cell, loOpt : IntInf.int option, hiOpt : IntInf.int option) : bool =
                let
                  val loOk =
                    case loOpt of
                      NONE => true
                    | SOME lo =>
                        (case cell of
                           ICAll => false
                         | ICBelow _ => false
                         | ICAbove loC => IntInf.>= (loC, lo)
                         | ICClosed (loC, _) => IntInf.>= (loC, lo))
                  val hiOk =
                    case hiOpt of
                      NONE => true
                    | SOME hi =>
                        (case cell of
                           ICAll => false
                         | ICBelow hiC => IntInf.<= (hiC, hi)
                         | ICAbove _ => false
                         | ICClosed (_, hiC) => IntInf.<= (hiC, hi))
                in
                  loOk andalso hiOk
                end

              fun cellEqualsInt (cell : int_cell, z : IntInf.int) : bool =
                case cell of
                  ICClosed (a, b) => IntInf.compare (a, z) = EQUAL andalso IntInf.compare (b, z) = EQUAL
                | _ => false

              fun leaf t =
                case t of
                  TSAtom symVal =>
                    (case symNameOf symVal of
                       SOME "FIXNUM" =>
                         buildCellBdd (mgr, bitVars, kCount, fn i =>
                           cellInClosedRange (Vector.sub (cellVec, i), SOME V.fixMin, SOME V.fixMax))
                     | SOME "BIGNUM" =>
                         buildCellBdd (mgr, bitVars, kCount, fn i =>
                           not (cellInClosedRange (Vector.sub (cellVec, i), SOME V.fixMin, SOME V.fixMax)))
                     | SOME "BIT" =>
                         buildCellBdd (mgr, bitVars, kCount, fn i =>
                           cellInClosedRange (Vector.sub (cellVec, i), SOME z0, SOME z1))
                     | SOME "UNSIGNED-BYTE" =>
                         buildCellBdd (mgr, bitVars, kCount, fn i =>
                           cellInClosedRange (Vector.sub (cellVec, i), SOME z0, NONE))
                     | _ => Bdd.zero mgr)
                | TSMember xs =>
                    buildCellBdd (mgr, bitVars, kCount, fn i =>
                      let val cell = Vector.sub (cellVec, i) in
                        List.exists (fn x =>
                          case V.valToIntInf x of
                            SOME z => cellEqualsInt (cell, z)
                          | NONE => false) xs
                      end)
                | TSEql x =>
                    (case V.valToIntInf x of
                       SOME z =>
                         buildCellBdd (mgr, bitVars, kCount, fn i => cellEqualsInt (Vector.sub (cellVec, i), z))
                     | NONE => Bdd.zero mgr)
                | TSNumRange (nm, lo, hi) =>
                    if nm = "INTEGER" orelse nm = "RATIONAL" orelse nm = "REAL" then
                      (case (boundToRat lo, boundToRat hi) of
                         (SOME loR, SOME hiR) =>
                           let val (izLo, izHi) = projectRatToIntBounds (loR, hiR) in
                             buildCellBdd (mgr, bitVars, kCount, fn i =>
                               cellInClosedRange (Vector.sub (cellVec, i), izLo, izHi))
                           end
                       | _ => Bdd.zero mgr)
                    else Bdd.zero mgr
                | TSMod n =>
                    if IntInf.> (n, z0) then
                      buildCellBdd (mgr, bitVars, kCount, fn i =>
                        cellInClosedRange (Vector.sub (cellVec, i), SOME z0, SOME (IntInf.- (n, z1))))
                    else Bdd.zero mgr
                | TSSignedByte NONE => Bdd.one mgr
                | TSSignedByte (SOME bits) =>
                    if bits > 0 andalso bits <= 4096 then
                      let val lim = IntInf.<< (z1, Word.fromInt (bits - 1)) in
                        buildCellBdd (mgr, bitVars, kCount, fn i =>
                          cellInClosedRange (Vector.sub (cellVec, i), SOME (IntInf.~ lim), SOME (IntInf.- (lim, z1))))
                      end
                    else Bdd.zero mgr
                | TSUnsignedByte NONE =>
                    buildCellBdd (mgr, bitVars, kCount, fn i =>
                      cellInClosedRange (Vector.sub (cellVec, i), SOME z0, NONE))
                | TSUnsignedByte (SOME bits) =>
                    if bits > 0 andalso bits <= 4096 then
                      let val lim = IntInf.<< (z1, Word.fromInt bits) in
                        buildCellBdd (mgr, bitVars, kCount, fn i =>
                          cellInClosedRange (Vector.sub (cellVec, i), SOME z0, SOME (IntInf.- (lim, z1))))
                      end
                    else Bdd.zero mgr
                | _ => Bdd.zero mgr

              val valid = buildCellBdd (mgr, bitVars, kCount, fn _ => true)
              val phi1 = evalInBdd (mgr, numBits, DInt, leaf, ts1)
              val phi2 = evalInBdd (mgr, numBits, DInt, leaf, ts2)
            in
              solveDiffBdd (mgr, uVars, valid, phi1, phi2)
            end

          (* 5. Ratio intervals on DRatio (covering Q \ Z) *)
          fun checkRatioDomain () : bdd_check =
            let
              val pts = sortUniqueRats (!ratCutsAcc)
              datatype rat_cell =
                  RCBelow of Rational.t
                | RCOpen of Rational.t * Rational.t
                | RCPoint of Rational.t (* guaranteed non-integer *)
                | RCAbove of Rational.t
                | RCAll
              val cells : rat_cell list =
                case pts of
                  [] => [RCAll]
                | q0 :: rest =>
                    let
                      fun addPoint (q, acc) =
                        if Rational.isInt q then acc else RCPoint q :: acc
                      fun loop (_, [], acc) = List.rev acc
                        | loop (prev, q :: qs, acc) =
                            let
                              val acc1 = RCOpen (prev, q) :: acc
                              val acc2 = addPoint (q, acc1)
                            in
                              loop (q, qs, acc2)
                            end
                      val initAcc = addPoint (q0, [RCBelow q0])
                      val lastQ = case List.rev pts of h :: _ => h | [] => q0
                    in
                      loop (q0, rest, initAcc) @ [RCAbove lastQ]
                    end
              val cellVec = Vector.fromList cells
              val kCount = Vector.length cellVec
              val numBits = bitsNeeded kCount
              val mgr = Bdd.create ()
              val bitVars = Vector.tabulate (numBits, fn i => i)
              val uVars = makeUVars numBits

              fun cellInRatRange (cell : rat_cell, loOpt : (Rational.t * bool) option, hiOpt : (Rational.t * bool) option) : bool =
                let
                  val loOk =
                    case loOpt of
                      NONE => true
                    | SOME (q, inc) =>
                        (case cell of
                           RCAll => false
                         | RCBelow _ => false
                         | RCOpen (a, _) => Rational.>= (a, q)
                         | RCPoint p => if inc then Rational.>= (p, q) else Rational.> (p, q)
                         | RCAbove a => Rational.>= (a, q))
                  val hiOk =
                    case hiOpt of
                      NONE => true
                    | SOME (q, inc) =>
                        (case cell of
                           RCAll => false
                         | RCBelow b => Rational.<= (b, q)
                         | RCOpen (_, b) => Rational.<= (b, q)
                         | RCPoint p => if inc then Rational.<= (p, q) else Rational.< (p, q)
                         | RCAbove _ => false)
                in
                  loOk andalso hiOk
                end

              fun leaf t =
                case t of
                  TSNumRange (nm, lo, hi) =>
                    if nm = "RATIONAL" orelse nm = "REAL" then
                      (case (boundToRat lo, boundToRat hi) of
                         (SOME loR, SOME hiR) =>
                           buildCellBdd (mgr, bitVars, kCount, fn i =>
                             cellInRatRange (Vector.sub (cellVec, i), loR, hiR))
                       | _ => Bdd.zero mgr)
                    else Bdd.zero mgr
                | TSMember xs =>
                    buildCellBdd (mgr, bitVars, kCount, fn i =>
                      case Vector.sub (cellVec, i) of
                        RCPoint p =>
                          List.exists (fn V.Rat q => q = p | _ => false) xs
                      | _ => false)
                | TSEql (V.Rat q) =>
                    buildCellBdd (mgr, bitVars, kCount, fn i =>
                      case Vector.sub (cellVec, i) of RCPoint p => p = q | _ => false)
                | _ => Bdd.zero mgr

              val valid = buildCellBdd (mgr, bitVars, kCount, fn _ => true)
              val phi1 = evalInBdd (mgr, numBits, DRatio, leaf, ts1)
              val phi2 = evalInBdd (mgr, numBits, DRatio, leaf, ts2)
            in
              solveDiffBdd (mgr, uVars, valid, phi1, phi2)
            end

          (* 6. Single-float / Double-float ordinal intervals (splitting ord=0 into +0.0 and -0.0!) *)
          fun checkFloatDomain (isSingle : bool) : bdd_check =
            let
              val dom = if isSingle then DSFloat else DDFloat
              val minOrd = if isSingle then minF32Ord else minF64Ord
              val maxOrd = if isSingle then maxF32Ord else maxF64Ord
              val rawCuts = if isSingle then !sfCutsAcc else !dfCutsAcc
              val hasZeroMember =
                List.exists (fn v =>
                  case (isSingle, v) of
                    (true, V.SFloat f) => Real.== (f, 0.0)
                  | (false, V.DFloat f) => Real.== (f, 0.0)
                  | _ => false) memberVals
              val cuts0 = minOrd :: IntInf.+ (maxOrd, z1) :: rawCuts
              val cuts1 = if hasZeroMember then z0 :: z1 :: cuts0 else cuts0
              val cuts =
                List.filter (fn c => IntInf.>= (c, minOrd) andalso IntInf.<= (c, IntInf.+ (maxOrd, z1)))
                  (sortUniqueIntInf cuts1)

              datatype flt_cell =
                  FCInterval of IntInf.int * IntInf.int
                | FCZeroPos
                | FCZeroNeg

              val cells : flt_cell list =
                let
                  fun build ([], acc) = List.rev acc
                    | build ([_], acc) = List.rev acc
                    | build (a :: (rest as b :: _), acc) =
                        let
                          val hi = IntInf.- (b, z1)
                          val acc' =
                            if hasZeroMember andalso IntInf.compare (a, z0) = EQUAL andalso IntInf.compare (hi, z0) = EQUAL then
                              FCZeroNeg :: FCZeroPos :: acc
                            else
                              FCInterval (a, hi) :: acc
                        in
                          build (rest, acc')
                        end
                in
                  build (cuts, [])
                end
              val cellVec = Vector.fromList cells
              val kCount = Vector.length cellVec
              val numBits = bitsNeeded kCount
              val mgr = Bdd.create ()
              val bitVars = Vector.tabulate (numBits, fn i => i)
              val uVars = makeUVars numBits

              fun cellInOrdRange (cell : flt_cell, loZ : IntInf.int, hiZ : IntInf.int) : bool =
                let
                  val (ca, cb) =
                    case cell of
                      FCInterval (a, b) => (a, b)
                    | FCZeroPos => (z0, z0)
                    | FCZeroNeg => (z0, z0)
                in
                  IntInf.>= (ca, loZ) andalso IntInf.<= (cb, hiZ)
                end

              fun cellMatchesFloatVal (cell : flt_cell, f : real) : bool =
                if Real.== (f, 0.0) then
                  case cell of
                    FCZeroPos => not (Real.signBit f)
                  | FCZeroNeg => Real.signBit f
                  | _ => false
                else
                  let val ordFn = if isSingle then float32Ord else float64Ord in
                    case (ordFn f, cell) of
                      (SOME oVal, FCInterval (a, b)) =>
                        IntInf.compare (a, oVal) = EQUAL andalso IntInf.compare (b, oVal) = EQUAL
                    | _ => false
                  end

              fun leaf t =
                case t of
                  TSNumRange (nm, lo, hi) =>
                    let
                      val okNm =
                        if isSingle then
                          nm = "SHORT-FLOAT" orelse nm = "SINGLE-FLOAT" orelse nm = "FLOAT" orelse nm = "REAL"
                        else
                          nm = "DOUBLE-FLOAT" orelse nm = "LONG-FLOAT" orelse nm = "FLOAT" orelse nm = "REAL"
                    in
                      if not okNm then Bdd.zero mgr
                      else
                        case (boundToRat lo, boundToRat hi) of
                          (SOME loR, SOME hiR) =>
                            let
                              val (loO, hiO) = projectRatToFloatOrdBounds (isSingle, loR, hiR)
                              val loZ = Option.valOf loO
                              val hiZ = Option.valOf hiO
                            in
                              buildCellBdd (mgr, bitVars, kCount, fn i =>
                                cellInOrdRange (Vector.sub (cellVec, i), loZ, hiZ))
                            end
                        | _ => Bdd.zero mgr
                    end
                | TSMember xs =>
                    buildCellBdd (mgr, bitVars, kCount, fn i =>
                      let val cell = Vector.sub (cellVec, i) in
                        List.exists (fn x =>
                          case (isSingle, x) of
                            (true, V.SFloat f) => cellMatchesFloatVal (cell, f)
                          | (false, V.DFloat f) => cellMatchesFloatVal (cell, f)
                          | _ => false) xs
                      end)
                | TSEql x =>
                    (case (isSingle, x) of
                       (true, V.SFloat f) =>
                         buildCellBdd (mgr, bitVars, kCount, fn i => cellMatchesFloatVal (Vector.sub (cellVec, i), f))
                     | (false, V.DFloat f) =>
                         buildCellBdd (mgr, bitVars, kCount, fn i => cellMatchesFloatVal (Vector.sub (cellVec, i), f))
                     | _ => Bdd.zero mgr)
                | _ => Bdd.zero mgr

              val valid = buildCellBdd (mgr, bitVars, kCount, fn _ => true)
              val phi1 = evalInBdd (mgr, numBits, dom, leaf, ts1)
              val phi2 = evalInBdd (mgr, numBits, dom, leaf, ts2)
            in
              solveDiffBdd (mgr, uVars, valid, phi1, phi2)
            end

          (* 7. Complex subdomains: DCompRat, DCompSF, DCompDF *)
          fun checkComplexDomain (dom : domain) : bdd_check =
            let
              fun leaf t =
                case t of
                  TSComplex NONE => true
                | TSComplex (SOME partSpec) =>
                    (case upgradeComplexPartSpec partSpec of
                       CUpgRational => dom = DCompRat
                     | CUpgSingleFloat => dom = DCompSF
                     | CUpgDoubleFloat => dom = DCompDF
                     | CUpgFloat => dom = DCompSF orelse dom = DCompDF
                     | CUpgReal => true)
                | _ => false
            in
              checkSimpleSingletonDomain (dom, leaf)
            end

          (* 8. Cons residual domain (Baker product-type BDD over car_i, cdr_i) *)
          fun checkConsResidualDomain () : bdd_check =
            let
              val uniqCons : (type_spec * type_spec) list =
                let
                  fun dedup [] = []
                    | dedup (p :: ps) = p :: dedup (List.filter (fn q => not (consPairEq (q, p))) ps)
                in
                  dedup consSpecs
                end
              val m = List.length uniqCons
              fun consIndex p =
                let
                  fun lp (_, []) = ~1
                    | lp (i, x :: xs) = if consPairEq (x, p) then i else lp (i + 1, xs)
                in
                  lp (0, uniqCons)
                end
              val mgr = Bdd.create ()
              (* Variable layout: 0..m-1 = car_i, m..2m-1 = cdr_i, 2m.. = uVars *)
              val uOffset = 2 * m
              val uVars = makeUVars uOffset
              fun leaf t =
                case t of
                  TSCons p =>
                    let val i = consIndex p in
                      Bdd.conj (mgr, Bdd.var (mgr, i), Bdd.var (mgr, m + i))
                    end
                | TSMember _ => Bdd.zero mgr
                | TSEql _ => Bdd.zero mgr
                | _ => Bdd.zero mgr
              val phi1 = evalInBdd (mgr, uOffset, DCons, leaf, ts1)
              val phi2 = evalInBdd (mgr, uOffset, DCons, leaf, ts2)
              val diff = Bdd.conj (mgr, phi1, Bdd.neg (mgr, phi2))
            in
              if Bdd.isZero (mgr, diff) then CheckEmpty
              else if m = 0 then
                let val defW = Bdd.forall (mgr, uVars, diff) in
                  if not (Bdd.isZero (mgr, defW)) then CheckWitness else CheckUncertain
                end
              else
                let
                  val tNil = TSAtom V.Nil
                  fun specsToAnd [] = TSAtom V.tVal
                    | specsToAnd [x] = x
                    | specsToAnd xs = TSAnd xs

                  fun isEmptyStatus (xs : type_spec list) : bdd_check =
                    let val (sub, cert) = subtypepSpecs (specsToAnd xs, tNil) in
                      if sub andalso cert then CheckEmpty
                      else if not sub andalso cert then CheckWitness
                      else CheckUncertain
                    end

                  fun searchCube (node : Bdd.node, carSpecs : type_spec list, cdrSpecs : type_spec list) : bdd_check =
                    if Bdd.isZero (mgr, node) then CheckEmpty
                    else if Bdd.isOne (mgr, node) then
                      (case (isEmptyStatus carSpecs, isEmptyStatus cdrSpecs) of
                         (CheckEmpty, _) => CheckEmpty
                       | (_, CheckEmpty) => CheckEmpty
                       | (CheckWitness, CheckWitness) => CheckWitness
                       | _ => CheckUncertain)
                    else
                      case Bdd.inspect (mgr, node) of
                        NONE => CheckEmpty
                      | SOME (v, lo, hi) =>
                          if v >= uOffset then
                            (* uVar already projected by caller or existential *)
                            let
                              val cHi = searchCube (hi, carSpecs, cdrSpecs)
                            in
                              if cHi = CheckWitness then CheckWitness
                              else
                                let val cLo = searchCube (lo, carSpecs, cdrSpecs) in
                                  if cLo = CheckWitness then CheckWitness
                                  else if cHi = CheckUncertain orelse cLo = CheckUncertain then CheckUncertain
                                  else CheckEmpty
                                end
                            end
                          else if v < m then
                            let
                              val (ta, _) = List.nth (uniqCons, v)
                              val hiSpecs = ta :: carSpecs
                              val hiOk = isEmptyStatus hiSpecs
                              val resHi =
                                if hiOk = CheckEmpty then CheckEmpty
                                else searchCube (hi, hiSpecs, cdrSpecs)
                            in
                              if resHi = CheckWitness then CheckWitness
                              else
                                let
                                  val loSpecs = TSNot ta :: carSpecs
                                  val loOk = isEmptyStatus loSpecs
                                  val resLo =
                                    if loOk = CheckEmpty then CheckEmpty
                                    else searchCube (lo, loSpecs, cdrSpecs)
                                in
                                  if resLo = CheckWitness then CheckWitness
                                  else if resHi = CheckUncertain orelse resLo = CheckUncertain then CheckUncertain
                                  else CheckEmpty
                                end
                            end
                          else
                            let
                              val (_, td) = List.nth (uniqCons, v - m)
                              val hiSpecs = td :: cdrSpecs
                              val hiOk = isEmptyStatus hiSpecs
                              val resHi =
                                if hiOk = CheckEmpty then CheckEmpty
                                else searchCube (hi, carSpecs, hiSpecs)
                            in
                              if resHi = CheckWitness then CheckWitness
                              else
                                let
                                  val loSpecs = TSNot td :: cdrSpecs
                                  val loOk = isEmptyStatus loSpecs
                                  val resLo =
                                    if loOk = CheckEmpty then CheckEmpty
                                    else searchCube (lo, carSpecs, loSpecs)
                                in
                                  if resLo = CheckWitness then CheckWitness
                                  else if resHi = CheckUncertain orelse resLo = CheckUncertain then CheckUncertain
                                  else CheckEmpty
                                end
                            end

                  val diffDef = Bdd.forall (mgr, uVars, diff)
                  val resDef = searchCube (diffDef, [], [])
                in
                  if resDef = CheckWitness then CheckWitness
                  else if null uVars then resDef
                  else
                    case searchCube (diff, [], []) of
                      CheckEmpty => CheckEmpty
                    | _ => CheckUncertain
                end
            end

          (* 9. Array domain DArr -- factored per-rank, per-axis BDDs (O(rank) vars, no 2^rank blowup) *)
          fun checkArrDomain () : bdd_check =
            let
              val needSimple = !arrNeedSimple
              val all6Elems = [V.ElemNil, V.ElemBit, V.ElemU8, V.ElemChar, V.ElemDFloat, V.ElemT]
              fun dedupElems [] = []
                | dedupElems (e :: es) = e :: dedupElems (List.filter (fn x => x <> e) es)
              val mentElems = dedupElems (!arrElemsAcc)
              val otherElems = List.filter (fn e => not (List.exists (fn x => x = e) mentElems)) all6Elems
              val elemVec = Vector.fromList (case otherElems of [] => mentElems | e :: _ => mentElems @ [e])
              val elemCount = Vector.length elemVec
              val mentRanks = sortUniqueInts (!arrRanksAcc)
              val rankChoices : int option list = (List.map SOME mentRanks) @ [NONE]

              fun sizesForAxis (r : int, i : int) : int option vector =
                let
                  val szs =
                    List.mapPartial (fn (r0, i0, sz) => if r0 = r andalso i0 = i then SOME sz else NONE)
                      (!arrAxisAcc)
                  val uniq = sortUniqueInts szs
                in
                  Vector.fromList ((List.map SOME uniq) @ [NONE])
                end

              fun checkOneRank (rc : int option) : bdd_check =
                let
                  val mgr = Bdd.create ()
                  val simpleBits = if needSimple then 1 else 0
                  val elemOff = simpleBits
                  val elemBits = bitsNeeded elemCount
                  val elemVars = Vector.tabulate (elemBits, fn i => elemOff + i)
                  val (axisInfos, totalBits) =
                    case rc of
                      NONE => (Vector.fromList [], elemOff + elemBits)
                    | SOME r =>
                        let
                          fun build (i, off, acc) =
                            if i >= r then (Vector.fromList (List.rev acc), off)
                            else
                              let
                                val szVec = sizesForAxis (r, i)
                                val cnt = Vector.length szVec
                                val nb = bitsNeeded cnt
                                val vars = Vector.tabulate (nb, fn j => off + j)
                              in
                                build (i + 1, off + nb, (szVec, cnt, vars) :: acc)
                              end
                        in
                          build (0, elemOff + elemBits, [])
                        end
                  val uVars = makeUVars totalBits
                  val elemValid = buildCellBdd (mgr, elemVars, elemCount, fn _ => true)
                  val valid =
                    Vector.foldl (fn ((_, cnt, vars), acc) =>
                      Bdd.conj (mgr, acc, buildCellBdd (mgr, vars, cnt, fn _ => true)))
                      elemValid axisInfos

                  fun matchArr (reqSimple : bool, reqElem : V.cl_array_elem_type option, reqDims : int option list option) =
                    let
                      val spBdd =
                        if reqSimple andalso needSimple then Bdd.var (mgr, 0)
                        else Bdd.one mgr
                      val elBdd =
                        case reqElem of
                          NONE => Bdd.one mgr
                        | SOME re => buildCellBdd (mgr, elemVars, elemCount, fn i => Vector.sub (elemVec, i) = re)
                      val dimBdd =
                        case reqDims of
                          NONE => Bdd.one mgr
                        | SOME rds =>
                            (case rc of
                               NONE => Bdd.zero mgr
                             | SOME r =>
                                 if List.length rds <> r then Bdd.zero mgr
                                 else
                                   let
                                     fun goAxis (_, [], acc) = acc
                                       | goAxis (i, NONE :: rest, acc) = goAxis (i + 1, rest, acc)
                                       | goAxis (i, SOME d :: rest, acc) =
                                           let
                                             val (szVec, cnt, vars) = Vector.sub (axisInfos, i)
                                             val b = buildCellBdd (mgr, vars, cnt, fn j => Vector.sub (szVec, j) = SOME d)
                                           in
                                             goAxis (i + 1, rest, Bdd.conj (mgr, acc, b))
                                           end
                                   in
                                     goAxis (0, rds, Bdd.one mgr)
                                   end)
                    in
                      Bdd.conj (mgr, spBdd, Bdd.conj (mgr, elBdd, dimBdd))
                    end

                  fun leaf t =
                    case t of
                      TSAtom symVal =>
                        (case symNameOf symVal of
                           SOME "SIMPLE-ARRAY" => matchArr (true, NONE, NONE)
                         | SOME "VECTOR" => matchArr (false, NONE, SOME [NONE])
                         | SOME "SIMPLE-VECTOR" => matchArr (true, SOME V.ElemT, SOME [NONE])
                         | SOME "BIT-VECTOR" => matchArr (false, SOME V.ElemBit, SOME [NONE])
                         | SOME "SIMPLE-BIT-VECTOR" => matchArr (true, SOME V.ElemBit, SOME [NONE])
                         | SOME "STRING" =>
                             Bdd.disj (mgr,
                               matchArr (false, SOME V.ElemChar, SOME [NONE]),
                               matchArr (false, SOME V.ElemNil, SOME [NONE]))
                         | SOME "BASE-STRING" => matchArr (false, SOME V.ElemChar, SOME [NONE])
                         | SOME "SIMPLE-STRING" =>
                             Bdd.disj (mgr,
                               matchArr (true, SOME V.ElemChar, SOME [NONE]),
                               matchArr (true, SOME V.ElemNil, SOME [NONE]))
                         | SOME "SIMPLE-BASE-STRING" => matchArr (true, SOME V.ElemChar, SOME [NONE])
                         | SOME "SEQUENCE" => matchArr (false, NONE, SOME [NONE])
                         | _ => Bdd.zero mgr)
                    | TSArray {simple, elem, dims} =>
                        matchArr (simple, Option.map upgradeElemSpec elem, dims)
                    | _ => Bdd.zero mgr

                  val phi1 = evalInBdd (mgr, totalBits, DArr, leaf, ts1)
                  val phi2 = evalInBdd (mgr, totalBits, DArr, leaf, ts2)
                in
                  solveDiffBdd (mgr, uVars, valid, phi1, phi2)
                end

              fun loopRanks ([], sawUnc) = if sawUnc then CheckUncertain else CheckEmpty
                | loopRanks (rc :: rest, sawUnc) =
                    case checkOneRank rc of
                      CheckWitness => CheckWitness
                    | CheckUncertain => loopRanks (rest, true)
                    | CheckEmpty => loopRanks (rest, sawUnc)
            in
              loopRanks (rankChoices, false)
            end

          (* 10. Function domains *)
          fun checkFunDomain (dom : domain) : bdd_check =
            let
              val m = List.length funSpecs
              val mgr = Bdd.create ()
              val uVars = makeUVars m
              fun leaf t =
                case t of
                  TSFunction {args = NONE, ret = NONE} => Bdd.one mgr
                | TSFunction _ => Bdd.var (mgr, funSpecIndex t)
                | _ => Bdd.zero mgr
              val phi1 = evalInBdd (mgr, m, dom, leaf, ts1)
              val phi2 = evalInBdd (mgr, m, dom, leaf, ts2)
              val diff = Bdd.conj (mgr, phi1, Bdd.neg (mgr, phi2))
            in
              if Bdd.isZero (mgr, diff) then CheckEmpty
              else if m = 0 then
                let val defW = Bdd.forall (mgr, uVars, diff) in
                  if not (Bdd.isZero (mgr, defW)) then CheckWitness else CheckUncertain
                end
              else
                (* Check if difference disappears when ignoring function arg/ret refinements *)
                let
                  val fVars = List.tabulate (m, fn i => i)
                  val allU = fVars @ uVars
                  val defW = Bdd.forall (mgr, allU, diff)
                in
                  if not (Bdd.isZero (mgr, defW)) then CheckWitness else CheckUncertain
                end
            end

          (* 11. Single-inheritance structure domain DStruct *)
          fun checkStructDomain () : bdd_check =
            let
              val syms = sortUniqueStrs ("STRUCTURE-OBJECT" :: !structSymsAcc)
              val symVec = Vector.fromList syms
              val kCount = Vector.length symVec
              val numBits = bitsNeeded kCount
              val mgr = Bdd.create ()
              val bitVars = Vector.tabulate (numBits, fn i => i)
              val uVars = makeUVars numBits

              (* Cell i represents instances whose most-specific mentioned class is symVec[i] *)
              fun leaf t =
                case t of
                  TSAtom symVal =>
                    (case symNameOf symVal of
                       SOME nm =>
                         buildCellBdd (mgr, bitVars, kCount, fn i =>
                           isClassSubclass (Vector.sub (symVec, i), nm))
                     | NONE => Bdd.zero mgr)
                | _ => Bdd.zero mgr

              val valid = buildCellBdd (mgr, bitVars, kCount, fn _ => true)
              val phi1 = evalInBdd (mgr, numBits, DStruct, leaf, ts1)
              val phi2 = evalInBdd (mgr, numBits, DStruct, leaf, ts2)
            in
              solveDiffBdd (mgr, uVars, valid, phi1, phi2)
            end

          (* 12. Multiple-inheritance class/condition domain (DCond or DClos) *)
          fun checkMultiClassDomain (dom : domain, rootName : string, rawSyms : string list) : bdd_check =
            let
              val syms = sortUniqueStrs (rootName :: rawSyms)
              val n = List.length syms
              fun idxOf nm =
                let
                  fun lp (_, []) = ~1
                    | lp (i, x :: xs) = if x = nm then i else lp (i + 1, xs)
                in
                  lp (0, syms)
                end
              val mgr = Bdd.create ()
              val funExtra = if dom = DClos then List.length funSpecs else 0
              val uOffset = n + funExtra
              val uVars = makeUVars uOffset

              (* Subclass axioms: c_i => c_j whenever c_i <= c_j *)
              val axioms =
                List.foldl (fn (ci, acc) =>
                  let val vi = Bdd.var (mgr, idxOf ci) in
                    List.foldl (fn (cj, acc2) =>
                      if ci <> cj andalso isClassSubclass (ci, cj) then
                        Bdd.conj (mgr, acc2, Bdd.imp (mgr, vi, Bdd.var (mgr, idxOf cj)))
                      else acc2) acc syms
                  end) (Bdd.one mgr) syms

              (* Root class always holds on this domain *)
              val axioms = Bdd.conj (mgr, axioms, Bdd.var (mgr, idxOf rootName))

              fun leaf t =
                case t of
                  TSAtom symVal =>
                    (case symNameOf symVal of
                       SOME nm =>
                         if dom = DClos andalso nm = "FUNCTION" then
                           if idxOf "FUNCALLABLE-STANDARD-OBJECT" >= 0 then
                             Bdd.var (mgr, idxOf "FUNCALLABLE-STANDARD-OBJECT")
                           else Bdd.zero mgr
                         else
                           (case idxOf nm of
                              ~1 => Bdd.zero mgr
                            | idx => Bdd.var (mgr, idx))
                     | NONE => Bdd.zero mgr)
                | TSFunction {args = NONE, ret = NONE} =>
                    if dom = DClos then
                      (case idxOf "FUNCALLABLE-STANDARD-OBJECT" of
                         ~1 => Bdd.zero mgr
                       | idx => Bdd.var (mgr, idx))
                    else Bdd.zero mgr
                | TSFunction _ =>
                    if dom = DClos then
                      let
                        val fVar = Bdd.var (mgr, n + funSpecIndex t)
                      in
                        case idxOf "FUNCALLABLE-STANDARD-OBJECT" of
                          ~1 => Bdd.zero mgr
                        | idx => Bdd.conj (mgr, Bdd.var (mgr, idx), fVar)
                      end
                    else Bdd.zero mgr
                | _ => Bdd.zero mgr

              val phi1 = evalInBdd (mgr, uOffset, dom, leaf, ts1)
              val phi2 = evalInBdd (mgr, uOffset, dom, leaf, ts2)
              val diff = Bdd.conj (mgr, axioms, Bdd.conj (mgr, phi1, Bdd.neg (mgr, phi2)))
            in
              if Bdd.isZero (mgr, diff) then CheckEmpty
              else
                let
                  val extraFVars = if funExtra > 0 then List.tabulate (funExtra, fn i => n + i) else []
                  val diffDef = Bdd.forall (mgr, extraFVars @ uVars, diff)
                  (* Check whether any concrete pure class C_k witnesses diffDef *)
                  fun pureClassWitness (cls : string) : bool =
                    let
                      val restricted =
                        List.foldl (fn (other, d) =>
                          let val b = isClassSubclass (cls, other) in
                            Bdd.restrict (mgr, d, idxOf other, b)
                          end) diffDef syms
                    in
                      Bdd.isOne (mgr, restricted)
                    end
                in
                  if List.exists pureClassWitness syms then CheckWitness
                  else CheckUncertain
                end
            end

          val memberChecks = List.map checkMemberVal memberVals
        in
          if List.exists (fn c => c = CheckWitness) memberChecks then (false, true)
          else
            let
              val hasNullMem = List.exists (fn v => domainOfVal v = DNull) memberVals
              val hasTMem = List.exists (fn v => domainOfVal v = DTSym) memberVals
              val domainChecks = [
                if hasNullMem then CheckEmpty else checkSimpleSingletonDomain (DNull, fn _ => false),
                checkInfiniteResidualDomain DKeySym,
                if hasTMem then CheckEmpty else checkSimpleSingletonDomain (DTSym, fn _ => false),
                checkInfiniteResidualDomain DOtherSym,
                checkConsResidualDomain (),
                checkIntDomain (),
                checkRatioDomain (),
                checkFloatDomain true,
                checkFloatDomain false,
                checkComplexDomain DCompRat,
                checkComplexDomain DCompSF,
                checkComplexDomain DCompDF,
                checkStdCharDomain (),
                checkInfiniteResidualDomain DBaseCharOther,
                checkArrDomain (),
                checkFunDomain DFunCompiled,
                checkFunDomain DFunInterp,
                checkInfiniteResidualDomain DHashTab,
                checkInfiniteResidualDomain DPkg,
                checkInfiniteResidualDomain DPathPhys,
                checkInfiniteResidualDomain DPathLog,
                checkInfiniteResidualDomain DRandState,
                checkInfiniteResidualDomain DReadtable,
                checkInfiniteResidualDomain DRestart,
                checkInfiniteResidualDomain DStreamFile,
                checkInfiniteResidualDomain DStreamStr,
                checkInfiniteResidualDomain DStreamSyn,
                checkInfiniteResidualDomain DStreamBroad,
                checkInfiniteResidualDomain DStreamConcat,
                checkInfiniteResidualDomain DStreamTwoWay,
                checkInfiniteResidualDomain DStreamEcho,
                checkInfiniteResidualDomain DStreamOther,
                checkStructDomain (),
                checkMultiClassDomain (DCond, "CONDITION", !condSymsAcc),
                checkMultiClassDomain (DClos, "STANDARD-OBJECT",
                  "FUNCALLABLE-STANDARD-OBJECT" :: !closSymsAcc),
                checkInfiniteResidualDomain DUnknownObj
              ]
            in
              combineChecks (memberChecks @ domainChecks)
            end
        end

  and subtypepValues ({req = r1, opt = o1, rest = rest1}, {req = r2, opt = o2, rest = rest2}) : bool * bool =
    let
      val tNull = TSAtom (V.internCl "NULL")
      fun orNull t = TSOr [t, tNull]
      val maxLen = Int.max (List.length r1 + List.length o1, List.length r2 + List.length o2)
      fun posType1 i =
        if i < List.length r1 then List.nth (r1, i)
        else if i < List.length r1 + List.length o1 then orNull (List.nth (o1, i - List.length r1))
        else case rest1 of SOME r => orNull r | NONE => tNull
      fun posType2 i =
        if i < List.length r2 then List.nth (r2, i)
        else if i < List.length r2 + List.length o2 then orNull (List.nth (o2, i - List.length r2))
        else case rest2 of SOME r => orNull r | NONE => tNull
      fun loop (i, allCert) =
        if i >= maxLen then
          case (rest1, rest2) of
            (NONE, NONE) => (true, allCert)
          | (SOME a, SOME b) =>
              let val (s, c) = subtypepSpecs (a, b) in
                if not s andalso c then (false, true)
                else if not s then (false, false)
                else (true, allCert andalso c)
              end
          | (SOME a, NONE) =>
              let val (s, c) = subtypepSpecs (a, tNull) in
                if not s andalso c then (false, true)
                else if not s then (false, false)
                else (true, allCert andalso c)
              end
          | (NONE, SOME b) =>
              let val (s, c) = subtypepSpecs (tNull, b) in
                if not s andalso c then (false, true)
                else if not s then (false, false)
                else (true, allCert andalso c)
              end
        else
          let val (s, c) = subtypepSpecs (posType1 i, posType2 i) in
            if not s andalso c then (false, true)
            else if not s then (false, false)
            else loop (i + 1, allCert andalso c)
          end
    in
      loop (0, true)
    end

  and upgradeElemSpec (spec : type_spec) : V.cl_array_elem_type =
    case spec of
      TSAtom v =>
        (case symNameOf v of
           SOME "NIL" => V.ElemNil
         | SOME "EXTENDED-CHAR" => V.ElemNil
         | SOME "BIT" => V.ElemBit
         | SOME "CHARACTER" => V.ElemChar
         | SOME "BASE-CHAR" => V.ElemChar
         | SOME "STANDARD-CHAR" => V.ElemChar
         | SOME "DOUBLE-FLOAT" => V.ElemDFloat
         | SOME "LONG-FLOAT" => V.ElemDFloat
         | SOME "T" => V.ElemT
         | _ => upgradeElemSpecGeneral spec)
    | _ => upgradeElemSpecGeneral spec

  and upgradeElemSpecGeneral (spec : type_spec) : V.cl_array_elem_type =
    if subtypepSpecs (spec, TSAtom V.Nil) = (true, true) then V.ElemNil
    else if subtypepSpecs (spec, TSAtom (V.internCl "BIT")) = (true, true) then V.ElemBit
    else if subtypepSpecs (spec, TSUnsignedByte (SOME 8)) = (true, true) then V.ElemU8
    else if subtypepSpecs (spec, TSAtom (V.internCl "CHARACTER")) = (true, true) then V.ElemChar
    else if subtypepSpecs (spec, TSAtom (V.internCl "DOUBLE-FLOAT")) = (true, true) then V.ElemDFloat
    else V.ElemT

  and upgradeComplexPartSpec (spec : type_spec) : complex_upgrade =
    if subtypepSpecs (spec, TSAtom (V.internCl "RATIONAL")) = (true, true) then CUpgRational
    else if subtypepSpecs (spec, TSAtom (V.internCl "SINGLE-FLOAT")) = (true, true) then CUpgSingleFloat
    else if subtypepSpecs (spec, TSAtom (V.internCl "DOUBLE-FLOAT")) = (true, true) then CUpgDoubleFloat
    else if subtypepSpecs (spec, TSAtom (V.internCl "FLOAT")) = (true, true) then CUpgFloat
    else CUpgReal

  and checkTypeSpec (v : V.cl_val, ts : type_spec) : bool =
    case ts of
      TSAtom symVal =>
        (case symNameOf symVal of
           SOME "T" => true
         | SOME "NIL" => false
         | SOME "NULL" => (case v of V.Nil => true | _ => false)
         | SOME "BOOLEAN" =>
             (case v of
                V.Nil => true
              | _ => (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false))
         | SOME "SYMBOL" => Option.isSome (V.resolveSym v)
         | SOME "KEYWORD" =>
             (case V.resolveSym v of SOME s => ClSym.isKeyword s | NONE => false)
         | SOME "CONS" => (case v of V.Cons _ => true | _ => false)
         | SOME "LIST" => (case v of V.Nil => true | V.Cons _ => true | _ => false)
         | SOME "ATOM" => (case v of V.Cons _ => false | _ => true)
         | SOME "NUMBER" => N.isNumber v
         | SOME "COMPLEX" => N.isComplex v
         | SOME "REAL" => N.isReal v
         | SOME "RATIONAL" => N.isRational v
         | SOME "INTEGER" => N.isInteger v
         | SOME "FIXNUM" => N.isFixnum v
         | SOME "BIGNUM" => N.isBignum v
         | SOME "RATIO" => N.isRatio v
         | SOME "BIT" => (case v of V.Fixnum 0 => true | V.Fixnum 1 => true | _ => false)
         | SOME "FLOAT" => N.isFloat v
         | SOME "SHORT-FLOAT" => N.isSingleFloat v
         | SOME "SINGLE-FLOAT" => N.isSingleFloat v
         | SOME "DOUBLE-FLOAT" => N.isDoubleFloat v
         | SOME "LONG-FLOAT" => N.isDoubleFloat v
         | SOME "CHARACTER" => (case v of V.Char _ => true | _ => false)
         | SOME "BASE-CHAR" => (case v of V.Char _ => true | _ => false)
         | SOME "STANDARD-CHAR" => (case v of V.Char c => isStdCharCode c | _ => false)
         | SOME "EXTENDED-CHAR" => false
         | SOME "ARRAY" => (case v of V.Arr _ => true | _ => false)
         | SOME "SIMPLE-ARRAY" => (case v of V.Arr a => A.isSimpleArray a | _ => false)
         | SOME "VECTOR" => (case v of V.Arr a => A.isVector a | _ => false)
         | SOME "SIMPLE-VECTOR" =>
             (case v of
                V.Arr a => A.isVector a andalso A.isSimpleArray a andalso A.elemType a = V.ElemT
              | _ => false)
         | SOME "BIT-VECTOR" => (case v of V.Arr a => A.isBitVector a | _ => false)
         | SOME "SIMPLE-BIT-VECTOR" =>
             (case v of V.Arr a => A.isBitVector a andalso A.isSimpleArray a | _ => false)
         | SOME "STRING" => (case v of V.Arr a => A.isString a | _ => false)
         | SOME "SIMPLE-STRING" =>
             (case v of V.Arr a => A.isString a andalso A.isSimpleArray a | _ => false)
         | SOME "BASE-STRING" =>
             (case v of V.Arr a => A.isVector a andalso A.elemType a = V.ElemChar | _ => false)
         | SOME "SIMPLE-BASE-STRING" =>
             (case v of V.Arr a => A.isVector a andalso A.isSimpleArray a andalso A.elemType a = V.ElemChar | _ => false)
         | SOME "SEQUENCE" =>
             (case v of V.Nil => true | V.Cons _ => true | V.Arr a => A.isVector a | _ => false)
         | SOME "FUNCTION" =>
             (case v of
                V.Fun _ => true
              | V.Clos (V.ClClosInstance inst) => Option.isSome (!(#funcallable inst))
              | _ => false)
         | SOME "COMPILED-FUNCTION" => (case v of V.Fun _ => true | _ => false)
         | SOME "HASH-TABLE" => (case v of V.HashTab _ => true | _ => false)
         | SOME "PACKAGE" => (case v of V.Pkg _ => true | _ => false)
         | SOME "PATHNAME" => (case v of V.Pathname _ => true | _ => false)
         | SOME "LOGICAL-PATHNAME" =>
             (case v of V.Pathname (V.ClPathname p) => #logical p | _ => false)
         | SOME "RANDOM-STATE" => (case v of V.RandomState _ => true | _ => false)
         | SOME "READTABLE" => (case v of V.Readtable _ => true | _ => false)
         | SOME "RESTART" => (case v of V.Restart _ => true | _ => false)
         | SOME "STREAM" => (case v of V.Stream _ => true | _ => false)
         | SOME "FILE-STREAM" =>
             (case v of
                V.Stream (V.ClStream s) =>
                  (case #backing s of
                     V.StreamTextFileIn _ => true
                   | V.StreamTextFileOut _ => true
                   | V.StreamBinFileIn _ => true
                   | V.StreamBinFileOut _ => true
                   | _ => false)
              | _ => false)
         | SOME "STRING-STREAM" =>
             (case v of
                V.Stream (V.ClStream s) =>
                  (case #backing s of
                     V.StreamStringIn _ => true
                   | V.StreamStringOut _ => true
                   | _ => false)
              | _ => false)
         | SOME "SYNONYM-STREAM" =>
             (case v of
                V.Stream (V.ClStream s) =>
                  (case #backing s of
                     V.StreamSynonym _ => true
                   | V.StreamStdIn => true
                   | V.StreamStdOut => true
                   | V.StreamStdErr => true
                   | _ => false)
              | _ => false)
         | SOME "BROADCAST-STREAM" =>
             (case v of V.Stream (V.ClStream s) => (case #backing s of V.StreamBroadcast _ => true | _ => false) | _ => false)
         | SOME "CONCATENATED-STREAM" =>
             (case v of V.Stream (V.ClStream s) => (case #backing s of V.StreamConcatenated _ => true | _ => false) | _ => false)
         | SOME "TWO-WAY-STREAM" =>
             (case v of V.Stream (V.ClStream s) => (case #backing s of V.StreamTwoWay _ => true | _ => false) | _ => false)
         | SOME "ECHO-STREAM" =>
             (case v of V.Stream (V.ClStream s) => (case #backing s of V.StreamEcho _ => true | _ => false) | _ => false)
         | SOME "STRUCTURE-OBJECT" =>
             (case v of V.Struct _ => not (isConditionInstance v) | _ => false)
         | SOME "CONDITION" => isConditionInstance v
         | SOME "STANDARD-OBJECT" =>
             (case v of V.Clos _ => not (isConditionInstance v) | _ => false)
         | SOME nm =>
             if instanceMatchesClassName (v, nm) then true
             else
               (case !typepHook (v, symVal) of
                  SOME b => b
                | NONE => false)
         | NONE => false)
    | TSAnd xs => List.all (fn s => checkTypeSpec (v, s)) xs
    | TSOr xs => List.exists (fn s => checkTypeSpec (v, s)) xs
    | TSNot x => not (checkTypeSpec (v, x))
    | TSMember xs => List.exists (fn x => E.eql (v, x)) xs
    | TSEql x => E.eql (v, x)
    | TSSatisfies fnVal =>
        let
          val fnObj =
            case fnVal of
              V.Fun _ => fnVal
            | _ =>
                case V.resolveSym fnVal of
                  SOME s =>
                    (ClSym.symbolFunction (V.symRegistry, s)
                     handle ClSym.UndefinedFunction _ =>
                       C.error (C.makeSimpleCondition ("UNDEFINED-FUNCTION", "Undefined SATISFIES predicate", [("NAME", fnVal)])))
                | NONE => fnVal
        in
          V.isTruthy (C.callVal (fnObj, Vector.fromList [v]))
        end
    | TSCons (ta, td) =>
        (case v of
           V.Cons (ca, cd) => checkTypeSpec (!ca, ta) andalso checkTypeSpec (!cd, td)
         | _ => false)
    | TSNumRange (nm, lo, hi) =>
        let
          val baseOk =
            case nm of
              "INTEGER" => N.isInteger v
            | "RATIONAL" => N.isRational v
            | "REAL" => N.isReal v
            | "FLOAT" => N.isFloat v
            | "SHORT-FLOAT" => N.isSingleFloat v
            | "SINGLE-FLOAT" => N.isSingleFloat v
            | "DOUBLE-FLOAT" => N.isDoubleFloat v
            | "LONG-FLOAT" => N.isDoubleFloat v
            | _ => false
        in
          baseOk andalso checkLower (lo, v) andalso checkUpper (hi, v)
        end
    | TSMod n =>
        if IntInf.<= (n, z0) then false
        else
          (case V.valToIntInf v of
             SOME z => IntInf.>= (z, z0) andalso IntInf.< (z, n)
           | NONE => false)
    | TSSignedByte nOpt =>
        (case V.valToIntInf v of
           NONE => false
         | SOME z =>
             case nOpt of
               NONE => true
             | SOME bits =>
                 if bits <= 0 then false
                 else
                   let val lim = IntInf.<< (z1, Word.fromInt (bits - 1)) in
                     IntInf.>= (z, IntInf.~ lim) andalso IntInf.< (z, lim)
                   end)
    | TSUnsignedByte nOpt =>
        (case V.valToIntInf v of
           NONE => false
         | SOME z =>
             IntInf.>= (z, z0) andalso
             (case nOpt of
                NONE => true
              | SOME bits =>
                  if bits <= 0 then false
                  else IntInf.< (z, IntInf.<< (z1, Word.fromInt bits))))
    | TSArray {simple, elem, dims} =>
        (case v of
           V.Arr a =>
             (not simple orelse A.isSimpleArray a)
             andalso
             (case elem of
                NONE => true
              | SOME eSpec => A.elemType a = upgradeElemSpec eSpec)
             andalso
             (case dims of
                NONE => true
              | SOME dOpts =>
                  let val actual = A.dimensions a in
                    List.length dOpts = List.length actual andalso
                    ListPair.all (fn (NONE, _) => true | (SOME d1, d2) => d1 = d2) (dOpts, actual)
                  end)
         | _ => false)
    | TSComplex partOpt =>
        (case v of
           V.Complex (re, _) =>
             (case partOpt of
                NONE => true
              | SOME pSpec =>
                  (case (upgradeComplexPartSpec pSpec, re) of
                     (CUpgRational, V.Fix _) => true
                   | (CUpgRational, V.Big _) => true
                   | (CUpgRational, V.Ratio _) => true
                   | (CUpgSingleFloat, V.SingleFloat _) => true
                   | (CUpgDoubleFloat, V.DoubleFloat _) => true
                   | (CUpgFloat, V.SingleFloat _) => true
                   | (CUpgFloat, V.DoubleFloat _) => true
                   | (CUpgReal, _) => true
                   | _ => false))
         | _ => false)
    | TSFunction {args, ret} =>
        if Option.isSome args orelse Option.isSome ret then
          C.error (C.makeSimpleCondition ("TYPE-ERROR",
            "Compound FUNCTION type specifier cannot be used with TYPEP",
            [("DATUM", v), ("EXPECTED-TYPE", V.internCl "FUNCTION")]))
        else
          (case v of
             V.Fun _ => true
           | V.Clos (V.ClClosInstance inst) => Option.isSome (!(#funcallable inst))
           | _ => false)
    | TSValues _ =>
        C.error (C.makeSimpleCondition ("TYPE-ERROR",
          "VALUES type specifier cannot be used with TYPEP",
          [("DATUM", v), ("EXPECTED-TYPE", V.internCl "VALUES")]))
    | TSUnknown raw =>
        (case !typepHook (v, raw) of
           SOME b => b
         | NONE => false)

  fun typep (v : V.cl_val, specVal : V.cl_val) : bool =
    let
      val isValuesSpec =
        case symNameOf specVal of
          SOME "VALUES" => true
        | _ =>
            case specVal of
              V.Cons (ca, _) => symNameOf (!ca) = SOME "VALUES"
            | _ => false
    in
      if isValuesSpec then
        C.error (C.makeSimpleCondition ("ERROR", "TYPEP: VALUES is not a valid type specifier", []))
      else
        case !typepHook (v, specVal) of
          SOME b => b
        | NONE => checkTypeSpec (v, parseTypeSpec specVal)
    end

  fun subtypep (t1 : V.cl_val, t2 : V.cl_val) : bool * bool =
    case !subtypepHook (t1, t2) of
      SOME res => res
    | NONE =>
        if E.eq (t1, t2) then
          (case parseTypeSpec t1 of
             TSValues _ => subtypepSpecs (parseTypeSpec t1, parseTypeSpec t2)
           | _ => (true, true))
        else
          subtypepSpecs (parseTypeSpec t1, parseTypeSpec t2)

  fun upgradedArrayElementType (specVal : V.cl_val) : V.cl_val =
    if isStarSym specVal then V.tVal
    else elemTypeSym (upgradeElemSpec (parseTypeSpec specVal))

  fun upgradedComplexPartType (specVal : V.cl_val) : V.cl_val =
    if isStarSym specVal then V.internCl "REAL"
    else
      let val ts = parseTypeSpec specVal in
        if #1 (subtypepSpecs (ts, TSAtom V.Nil)) then V.Nil
        else
          case upgradeComplexPartSpec ts of
            CUpgRational => V.internCl "RATIONAL"
          | CUpgSingleFloat => V.internCl "SINGLE-FLOAT"
          | CUpgDoubleFloat => V.internCl "DOUBLE-FLOAT"
          | CUpgFloat => V.internCl "FLOAT"
          | CUpgReal => V.internCl "REAL"
      end

  (* ---- COERCE (CLHS section 4.4) ---- *)

  fun seqToList (targetSpec : V.cl_val, v : V.cl_val) : V.cl_val list =
    case v of
      V.Nil => []
    | V.Cons _ =>
        (case V.listToSml v of
           SOME xs => xs
         | NONE =>
             C.error (C.makeSimpleCondition ("TYPE-ERROR",
               "Cannot coerce improper list", [("DATUM", v), ("EXPECTED-TYPE", targetSpec)])))
    | V.Arr a =>
        if A.isVector a then
          List.tabulate (A.length a, fn i => A.rowMajorAref (a, i))
        else
          C.error (C.makeSimpleCondition ("TYPE-ERROR",
            "Cannot coerce non-vector array", [("DATUM", v), ("EXPECTED-TYPE", targetSpec)]))
    | _ =>
        C.error (C.makeSimpleCondition ("TYPE-ERROR",
          "Cannot coerce non-sequence", [("DATUM", v), ("EXPECTED-TYPE", targetSpec)]))

  fun coerce (v : V.cl_val, targetSpec : V.cl_val) : V.cl_val =
    case !coerceHook (v, targetSpec) of
      SOME res => res
    | NONE =>
        let
          val ts = parseTypeSpec targetSpec
          fun failCoerce msg =
            C.error (C.makeSimpleCondition ("TYPE-ERROR", msg, [("DATUM", v), ("EXPECTED-TYPE", targetSpec)]))
          fun checkPost (res : V.cl_val) : V.cl_val =
            if checkTypeSpec (res, ts) then res
            else failCoerce "Coerced value does not satisfy target type"
        in
          if checkTypeSpec (v, ts) then v
          else
            case ts of
              TSAtom symVal =>
                (case symNameOf symVal of
                   SOME "T" => v
                 | SOME "CHARACTER" =>
                     (case v of
                        V.Char _ => v
                      | V.Arr a =>
                          if A.isString a andalso A.length a = 1 then A.rowMajorAref (a, 0)
                          else failCoerce "Cannot coerce to CHARACTER"
                      | _ =>
                          case V.resolveSym v of
                            SOME s =>
                              let val cps = Utf8.explode (ClSym.name s) in
                                case cps of
                                  [cp] => V.Char cp
                                | _ => failCoerce "Cannot coerce symbol to CHARACTER"
                              end
                          | NONE => failCoerce "Cannot coerce to CHARACTER")
                 | SOME "BASE-CHAR" => coerce (v, V.internCl "CHARACTER")
                 | SOME "STANDARD-CHAR" => checkPost (coerce (v, V.internCl "CHARACTER"))
                 | SOME "FLOAT" =>
                     (case N.floatConv (v, NONE) of
                        N.NumOk r => r
                      | N.NumErr (_, m) => failCoerce m)
                 | SOME "SHORT-FLOAT" =>
                     (case N.floatConv (v, SOME (V.SFloat 0.0)) of
                        N.NumOk r => r
                      | N.NumErr (_, m) => failCoerce m)
                 | SOME "SINGLE-FLOAT" =>
                     (case N.floatConv (v, SOME (V.SFloat 0.0)) of
                        N.NumOk r => r
                      | N.NumErr (_, m) => failCoerce m)
                 | SOME "DOUBLE-FLOAT" =>
                     (case N.floatConv (v, SOME (V.DFloat 0.0)) of
                        N.NumOk r => r
                      | N.NumErr (_, m) => failCoerce m)
                 | SOME "LONG-FLOAT" =>
                     (case N.floatConv (v, SOME (V.DFloat 0.0)) of
                        N.NumOk r => r
                      | N.NumErr (_, m) => failCoerce m)
                 | SOME "COMPLEX" =>
                     (case v of
                        V.Complex _ => v
                      | _ =>
                          case N.complex (v, NONE) of
                            N.NumOk r => r
                          | N.NumErr (_, m) => failCoerce m)
                 | SOME "FUNCTION" =>
                     (case v of
                        V.Fun _ => v
                      | _ =>
                          case V.resolveSym v of
                            SOME s =>
                              if ClSym.isSpecialOp s then failCoerce "Cannot coerce special operator to FUNCTION"
                              else
                                (ClSym.symbolFunction (V.symRegistry, s)
                                 handle ClSym.UndefinedFunction _ => failCoerce "Cannot coerce undefined symbol to FUNCTION")
                          | NONE => failCoerce "Cannot coerce to FUNCTION")
                 | SOME "LIST" => V.smlToList (seqToList (targetSpec, v))
                 | SOME "VECTOR" => V.Arr (A.makeVector (seqToList (targetSpec, v)))
                 | SOME "SIMPLE-VECTOR" => V.Arr (A.makeVector (seqToList (targetSpec, v)))
                 | SOME "STRING" =>
                     let
                       val xs = seqToList (targetSpec, v)
                       val cps = List.map (fn V.Char c => c | _ => failCoerce "Cannot coerce element to STRING") xs
                     in
                       V.makeString (Utf8.implode cps)
                     end
                 | SOME "SIMPLE-STRING" => coerce (v, V.internCl "STRING")
                 | SOME "BASE-STRING" => coerce (v, V.internCl "STRING")
                 | SOME "SIMPLE-BASE-STRING" => coerce (v, V.internCl "STRING")
                 | SOME "BIT-VECTOR" =>
                     let
                       val xs = seqToList (targetSpec, v)
                       val bs = List.map (fn V.Fixnum 0 => false | V.Fixnum 1 => true | _ => failCoerce "Cannot coerce element to BIT-VECTOR") xs
                     in
                       V.Arr (A.makeBitVector bs)
                     end
                 | SOME "SIMPLE-BIT-VECTOR" => coerce (v, V.internCl "BIT-VECTOR")
                 | _ => failCoerce "Unsupported COERCE target type")
            | TSComplex partOpt =>
                (case partOpt of
                   NONE => coerce (v, V.internCl "COMPLEX")
                 | SOME pSpec =>
                     let
                       val (re, im) =
                         case v of
                           V.Complex (r, i) => (V.realToVal r, V.realToVal i)
                         | _ =>
                             if N.isReal v then (v, V.Fixnum 0)
                             else failCoerce "Cannot coerce non-number to COMPLEX"
                       val protoOpt =
                         case upgradeComplexPartSpec pSpec of
                           CUpgRational => NONE
                         | CUpgSingleFloat => SOME (V.SFloat 0.0)
                         | CUpgDoubleFloat => SOME (V.DFloat 0.0)
                         | CUpgFloat => SOME (V.SFloat 0.0)
                         | CUpgReal => NONE
                     in
                       case protoOpt of
                         NONE =>
                           (case N.complex (re, SOME im) of
                              N.NumOk r => r
                            | N.NumErr (_, m) => failCoerce m)
                       | SOME proto =>
                           let
                             val fre =
                               case N.floatConv (re, SOME proto) of
                                 N.NumOk r => r
                               | N.NumErr (_, m) => failCoerce m
                             val fim =
                               case N.floatConv (im, SOME proto) of
                                 N.NumOk r => r
                               | N.NumErr (_, m) => failCoerce m
                           in
                             case N.complex (fre, SOME fim) of
                               N.NumOk r => r
                             | N.NumErr (_, m) => failCoerce m
                           end
                     end)
            | TSNumRange (nm, _, _) =>
                if nm = "FLOAT" orelse nm = "SHORT-FLOAT" orelse nm = "SINGLE-FLOAT"
                   orelse nm = "DOUBLE-FLOAT" orelse nm = "LONG-FLOAT" then
                  checkPost (coerce (v, V.internCl nm))
                else failCoerce "Cannot coerce to numeric interval type"
            | TSOr [TSArray {elem = SOME (TSAtom charSym), dims, ...}, TSArray {elem = SOME (TSAtom V.Nil), ...}] =>
                if symNameOf charSym = SOME "CHARACTER" then
                  let
                    val xs = seqToList (targetSpec, v)
                    val n = List.length xs
                    val () =
                      case dims of
                        SOME [SOME expectedLen] =>
                          if n = expectedLen then () else failCoerce "Sequence length mismatch for COERCE"
                      | _ => ()
                    val cps = List.map (fn V.Char c => c | _ => failCoerce "Cannot coerce element to STRING") xs
                  in
                    V.makeString (Utf8.implode cps)
                  end
                else failCoerce "Unsupported COERCE target type"
            | TSArray {elem, dims, ...} =>
                let
                  val isRank1 =
                    case dims of
                      NONE => true
                    | SOME [NONE] => true
                    | SOME [SOME _] => true
                    | _ => false
                  val () = if isRank1 then () else failCoerce "Cannot coerce sequence to non-vector array"
                  val xs = seqToList (targetSpec, v)
                  val n = List.length xs
                  val () =
                    case dims of
                      SOME [SOME expectedLen] =>
                        if n = expectedLen then () else failCoerce "Sequence length mismatch for COERCE"
                    | _ => ()
                  val elType =
                    case elem of
                      NONE => V.ElemT
                    | SOME eSpec => upgradeElemSpec eSpec
                  val arr =
                    A.makeArray {
                      dims = [n],
                      elemType = elType,
                      initialElement = NONE,
                      initialContents = SOME (V.smlToList xs),
                      fillPtr = NONE,
                      adjustable = false,
                      displacedTo = NONE,
                      displacedOffset = 0
                    }
                in
                  V.Arr arr
                end
            | _ => failCoerce "Unsupported COERCE target type"
        end
end
