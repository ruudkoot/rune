(* Core Common Lisp runtime value representation, canonical `CL:NIL`/`CL:T`
   registries, and GC-safe lazy object identity (`cl_val_sig.sml`).

   Implements: CL_VAL *)
structure ClVal :> CL_VAL =
struct
  datatype cl_real =
      Big of IntInf.int
    | DoubleFloat of real
    | Fix of int
    | Ratio of Rational.t
    | SingleFloat of real

  datatype cl_array_elem_type =
      ElemNil
    | ElemBit
    | ElemU8
    | ElemChar
    | ElemDFloat
    | ElemT

  datatype hashtab_test =
      HtEq
    | HtEql
    | HtEqual
    | HtEqualp

  datatype path_comp =
      PathUnspec
    | PathNil
    | PathWild
    | PathExact of string
    | PathWildStr of {prefix : string, suffix : string}

  datatype path_dir_item =
      DirLit of string
    | DirWild
    | DirWildInferiors
    | DirUp
    | DirBack

  datatype path_dir =
      DirUnspec
    | DirAbs of path_dir_item list
    | DirRel of path_dir_item list

  datatype path_version =
      VerUnspec
    | VerNil
    | VerNewest
    | VerWild
    | VerInt of int

  datatype stream_dir =
      StreamIn
    | StreamOut
    | StreamInOut
    | StreamProbe

  datatype stream_elem_type =
      StreamChar
    | StreamU8
    | StreamS8

  datatype cl_val =
      Arr of cl_array
    | Bignum of IntInf.int
    | Char of int
    | Clos of cl_clos_instance
    | Complex of cl_real * cl_real
    | Cons of cl_val ref * cl_val ref
    | DFloat of real
    | Fixnum of int
    | Fun of cl_fun
    | HashTab of cl_hashtab
    | Nil
    | Pathname of cl_pathname
    | Pkg of ClPackage.package
    | RandomState of Random.gen ref
    | Rat of Rational.t
    | Readtable of cl_readtable
    | Restart of cl_restart
    | SFloat of real
    | Stream of cl_stream
    | Struct of cl_struct
    | Sym of cl_val ClSym.cell
    | Unbound

  and cl_fun =
      Fun0 of unit -> cl_val
    | Fun1 of cl_val -> cl_val
    | Fun2 of cl_val * cl_val -> cl_val
    | Fun3 of cl_val * cl_val * cl_val -> cl_val
    | Fun4 of cl_val * cl_val * cl_val * cl_val -> cl_val
    | FunN of cl_val vector -> cl_val
    | FunNamed of string * cl_fun

  and cl_array_data =
      DataNil of int
    | DataBit of Word8Array.array
    | DataU8 of Word8Array.array
    | DataChar of int array
    | DataDFloat of RealArray.array
    | DataT of cl_val array

  and cl_array = ClArray of {
    id : int,
    elemType : cl_array_elem_type,
    dims : int list ref,
    totalSize : int ref,
    data : cl_array_data ref,
    fillPtr : int option ref,
    adjustable : bool,
    displacedTo : cl_array option ref,
    displacedOffset : int ref
  }

  and cl_hashtab = ClHashTab of {
    id : int,
    test : hashtab_test,
    buckets : (cl_val * cl_val) list array ref,
    count : int ref,
    rehashSize : real,
    rehashSizeVal : cl_val,
    rehashThreshold : real
  }

  and class_wrapper = ClassWrapper of {
    id : int,
    classObj : cl_val ref,
    className : ClSym.sym,
    slotNames : ClSym.sym vector,
    obsolete : bool ref,
    updateFn : (cl_clos_instance -> unit) option ref
  }

  and cl_clos_instance = ClClosInstance of {
    id : int,
    wrapper : class_wrapper ref,
    slots : cl_val array ref,
    funcallable : cl_fun option ref
  }

  and cl_struct_desc = ClStructDesc of {
    id : int,
    name : ClSym.sym,
    parent : cl_struct_desc option,
    slotNames : ClSym.sym vector,
    printFn : cl_fun option
  }

  and cl_struct = ClStruct of {
    id : int,
    desc : cl_struct_desc,
    slots : cl_val array
  }

  and cl_restart = ClRestart of {
    id : int,
    name : ClSym.sym,
    function : cl_fun,
    interactive : cl_fun option,
    report : cl_fun option,
    test : cl_fun option,
    conditions : cl_val list ref
  }

  and cl_readtable = ClReadtable of {
    id : int,
    caseMode : int ref,
    payload : exn option ref
  }

  and cl_pathname = ClPathname of {
    id : int,
    host : string option,
    device : string option,
    directory : path_dir,
    name : path_comp,
    ptype : path_comp,
    version : path_version,
    logical : bool
  }

  and stream_backing =
      StreamStdIn
    | StreamStdOut
    | StreamStdErr
    | StreamTextFileIn of {path : string, ins : TextIO.instream}
    | StreamTextFileOut of {path : string, outs : TextIO.outstream}
    | StreamBinFileIn of {path : string, ins : BinIO.instream}
    | StreamBinFileOut of {path : string, outs : BinIO.outstream}
    | StreamStringIn of {codes : int array, cursor : int ref, endIdx : int}
    | StreamStringOut of {chunks : int list list ref, len : int ref}
    | StreamSynonym of cl_val ClSym.cell
    | StreamBroadcast of cl_stream list
    | StreamConcatenated of cl_stream list ref
    | StreamTwoWay of {input : cl_stream, output : cl_stream}
    | StreamEcho of {input : cl_stream, output : cl_stream}
    | StreamGray of exn

  and cl_stream = ClStream of {
    id : int,
    dir : stream_dir,
    elemType : stream_elem_type,
    closed : bool ref,
    unreadChars : int list ref,
    unreadBytes : Word8.word list ref,
    column : int ref,
    backing : stream_backing
  }

  (* ---- Global package & symbol registries ---- *)

  val pkgRegistry : ClPackage.registry = ClPackage.newRegistry ()

  fun wrapSymFn (s : ClSym.sym) : cl_val =
    if ClSym.isNil s then Nil
    else Unbound

  val symRegistry : cl_val ClSym.registry =
    let
      val reg = ClSym.newRegistry {
        unbound = Unbound,
        nilVal = Nil,
        tVal = Unbound,
        wrapSym = wrapSymFn
      }
      val tCell = ClSym.cellOf (reg, ClSym.tSym)
      val tv = Sym tCell
      val () = ClSym.setSymbolValueInit (reg, ClSym.tSym, tv)
      val _ = ClSym.cellOf (reg, ClSym.nilSym)
    in
      reg
    end

  val tVal : cl_val = Sym (ClSym.cellOf (symRegistry, ClSym.tSym))

  fun isTruthy (Nil : cl_val) : bool = false
    | isTruthy _ = true

  fun boolVal (b : bool) : cl_val =
    if b then tVal else Nil

  (* ---- Fixnum bounds & numeric constructors ---- *)

  val fixnumWidth : int =
    case Int.precision of
      SOME p => p
    | NONE => 63

  val fixMax : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, Word.fromInt 62), IntInf.fromInt 1)

  val fixMin : IntInf.int =
    case Int.minInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.~ (IntInf.<< (IntInf.fromInt 1, Word.fromInt 62))

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin) andalso IntInf.<= (z, fixMax)

  fun intInfToVal (z : IntInf.int) : cl_val =
    if fitsFixnum z then Fixnum (IntInf.toInt z)
    else Bignum z

  fun valToIntInf (v : cl_val) : IntInf.int option =
    case v of
      Fixnum n => SOME (IntInf.fromInt n)
    | Bignum z => SOME z
    | _ => NONE

  fun ratToVal (q : Rational.t) : cl_val =
    if Rational.isInt q then intInfToVal (Rational.num q)
    else Rat q

  fun realToSingle (r : real) : real =
    Real32.toLarge (Real32.fromLarge IEEEReal.TO_NEAREST r)

  fun realToVal (rn : cl_real) : cl_val =
    case rn of
      Fix n => Fixnum n
    | Big z => intInfToVal z
    | Ratio q => ratToVal q
    | SingleFloat f => SFloat (realToSingle f)
    | DoubleFloat f => DFloat f

  fun valToReal (v : cl_val) : cl_real option =
    case v of
      Fixnum n => SOME (Fix n)
    | Bignum z => SOME (if fitsFixnum z then Fix (IntInf.toInt z) else Big z)
    | Rat q =>
        if Rational.isInt q then
          let val n = Rational.num q in
            SOME (if fitsFixnum n then Fix (IntInf.toInt n) else Big n)
          end
        else SOME (Ratio q)
    | SFloat f => SOME (SingleFloat f)
    | DFloat f => SOME (DoubleFloat f)
    | _ => NONE

  fun normExactReal (rn : cl_real) : cl_real =
    case rn of
      Fix n => Fix n
    | Big z => if fitsFixnum z then Fix (IntInf.toInt z) else Big z
    | Ratio q =>
        if Rational.isInt q then
          let val n = Rational.num q in
            if fitsFixnum n then Fix (IntInf.toInt n) else Big n
          end
        else Ratio q
    | SingleFloat f => SingleFloat (realToSingle f)
    | DoubleFloat f => DoubleFloat f

  fun realToDouble (rn : cl_real) : real =
    case rn of
      Fix n => Real.fromLargeInt (IntInf.fromInt n)
    | Big z => Rational.toReal (Rational.fromIntInf z)
    | Ratio q => Rational.toReal q
    | SingleFloat f => f
    | DoubleFloat f => f

  fun isExactZeroReal (Fix 0) = true
    | isExactZeroReal (Big z) = IntInf.compare (z, IntInf.fromInt 0) = EQUAL
    | isExactZeroReal (Ratio q) = Rational.isZero q
    | isExactZeroReal _ = false

  fun makeComplex (re : cl_real, im : cl_real) : cl_val =
    if isExactZeroReal im then realToVal re
    else
      case (re, im) of
        (DoubleFloat d, _) => Complex (DoubleFloat d, DoubleFloat (realToDouble im))
      | (_, DoubleFloat d) => Complex (DoubleFloat (realToDouble re), DoubleFloat d)
      | (SingleFloat s, _) => Complex (SingleFloat (realToSingle s), SingleFloat (realToSingle (realToDouble im)))
      | (_, SingleFloat s) => Complex (SingleFloat (realToSingle (realToDouble re)), SingleFloat (realToSingle s))
      | _ => Complex (normExactReal re, normExactReal im)

  (* ---- Symbols, conses, strings ---- *)

  fun symToVal (s : ClSym.sym) : cl_val =
    if ClSym.isNil s then Nil
    else
      let
        val cell = ClSym.cellOf (symRegistry, s)
        val () =
          if ClSym.isKeyword s then
            case !(ClSym.cellValRef cell) of
              Unbound => ClSym.cellValRef cell := Sym cell
            | _ => ()
          else ()
      in
        Sym cell
      end

  fun resolveSym (Nil : cl_val) : ClSym.sym option = SOME ClSym.nilSym
    | resolveSym (Sym cell) = SOME (ClSym.cellSym cell)
    | resolveSym _ = NONE

  fun internInPkg (pkgName : string, symName : string) : cl_val =
    case ClPackage.findPackage (pkgRegistry, pkgName) of
      NONE =>
        raise ClPackage.PackageError {
          pkgName = SOME pkgName,
          message = "package " ^ pkgName ^ " does not exist"
        }
    | SOME pkg =>
        let val (s, _) = ClPackage.intern (pkgRegistry, symName, pkg) in
          symToVal s
        end

  fun internCl (name : string) : cl_val =
    let val (s, _) = ClPackage.intern (pkgRegistry, name, ClPackage.clPackage pkgRegistry) in
      symToVal s
    end

  fun internKw (name : string) : cl_val =
    let val (s, _) = ClPackage.intern (pkgRegistry, name, ClPackage.keywordPackage pkgRegistry) in
      symToVal s
    end

  fun makeUninterned (name : string) : cl_val =
    symToVal (ClSym.makeSymbol name)

  fun cons (a : cl_val, d : cl_val) : cl_val =
    Cons (ref a, ref d)

  fun listToSml (v : cl_val) : cl_val list option =
    let
      fun step (Cons (_, cd)) = SOME (!cd)
        | step _ = NONE
      fun loop (Nil, _, acc) = SOME (List.rev acc)
        | loop (Cons (ca, cd), hare, acc) =
            let
              val nextSlow = !cd
              val acc' = !ca :: acc
            in
              case hare of
                SOME h =>
                  (case step h of
                     NONE => loop (nextSlow, NONE, acc')
                   | SOME h1 =>
                       (case step h1 of
                          NONE => loop (nextSlow, NONE, acc')
                        | SOME h2 =>
                            if Runtime.same (nextSlow, h2) then NONE
                            else loop (nextSlow, SOME h2, acc')))
              | NONE => loop (nextSlow, NONE, acc')
            end
        | loop _ = NONE
    in
      loop (v, SOME v, [])
    end

  fun smlToList (xs : cl_val list) : cl_val =
    List.foldr (fn (x, acc) => Cons (ref x, ref acc)) Nil xs

  val nextObjIdCounter : int ref = ref 1

  fun freshObjId () : int =
    let val id = !nextObjIdCounter in
      nextObjIdCounter := id + 1;
      id
    end

  fun makeString (s : string) : cl_val =
    let
      val cps = Utf8.explode s
      val arr = Array.fromList cps
      val n = Array.length arr
    in
      Arr (ClArray {
        id = freshObjId (),
        elemType = ElemChar,
        dims = ref [n],
        totalSize = ref n,
        data = ref (DataChar arr),
        fillPtr = ref NONE,
        adjustable = false,
        displacedTo = ref NONE,
        displacedOffset = ref 0
      })
    end

  fun strToUtf8 (ClArray a : cl_array) : string =
    let
      val n =
        case !(#fillPtr a) of
          SOME fp => fp
        | NONE => !(#totalSize a)
      fun readAt (ClArray arrRec, idx : int) : int =
        case !(#displacedTo arrRec) of
          SOME target => readAt (target, !(#displacedOffset arrRec) + idx)
        | NONE =>
            (case !(#data arrRec) of
               DataChar vec => Array.sub (vec, idx)
             | _ => 0)
      fun loop (i, acc) =
        if i < 0 then acc
        else loop (i - 1, readAt (ClArray a, i) :: acc)
    in
      Utf8.implode (loop (n - 1, []))
    end

  (* ---- Tags and GC-safe lazy obj_id ---- *)

  fun valTag (v : cl_val) : int =
    case v of
      Arr _ => 0
    | Bignum _ => 1
    | Char _ => 2
    | Clos _ => 3
    | Complex _ => 4
    | Cons _ => 5
    | DFloat _ => 6
    | Fixnum _ => 7
    | Fun _ => 8
    | HashTab _ => 9
    | Nil => 10
    | Pathname _ => 11
    | Pkg _ => 12
    | RandomState _ => 13
    | Rat _ => 14
    | Readtable _ => 15
    | Restart _ => 16
    | SFloat _ => 17
    | Stream _ => 18
    | Struct _ => 19
    | Sym _ => 20
    | Unbound => 21

  fun realTag (r : cl_real) : int =
    case r of
      Big _ => 0
    | DoubleFloat _ => 1
    | Fix _ => 2
    | Ratio _ => 3
    | SingleFloat _ => 4

  fun funTag (f : cl_fun) : int =
    case f of
      Fun0 _ => 0
    | Fun1 _ => 1
    | Fun2 _ => 2
    | Fun3 _ => 3
    | Fun4 _ => 4
    | FunN _ => 5
    | FunNamed _ => 6

  val objIdBucketCount = 256
  val objIdBuckets : (cl_val * int) list array = Array.array (objIdBucketCount, [])
  val nextLazyId = ref 1000000

  fun objShapeHint (v : cl_val) : int =
    case v of
      Arr (ClArray a) => #id a
    | Clos (ClClosInstance c) => #id c
    | HashTab (ClHashTab h) => #id h
    | Pathname (ClPathname p) => #id p
    | Pkg p => ClPackage.packageId p
    | Readtable (ClReadtable r) => #id r
    | Restart (ClRestart r) => #id r
    | Stream (ClStream s) => #id s
    | Struct (ClStruct s) => #id s
    | Sym c => ClSym.id (ClSym.cellSym c)
    | Fixnum n => n
    | Char c => c
    | Bignum z => IntInf.toInt (IntInf.andb (z, IntInf.fromInt 0xFFFF))
    | _ => 0

  fun sameHeapObj (a : cl_val, b : cl_val) : bool =
    if Runtime.same (a, b) then true
    else
      case (a, b) of
        (Nil, Nil) => true
      | (Unbound, Unbound) => true
      | (Fixnum x, Fixnum y) => x = y
      | (Char x, Char y) => x = y
      | (Cons (r1, _), Cons (r2, _)) => r1 = r2
      | (Arr (ClArray a1), Arr (ClArray a2)) => #id a1 = #id a2
      | (Clos (ClClosInstance c1), Clos (ClClosInstance c2)) => #id c1 = #id c2
      | (HashTab (ClHashTab h1), HashTab (ClHashTab h2)) => #id h1 = #id h2
      | (Pathname (ClPathname p1), Pathname (ClPathname p2)) => #id p1 = #id p2
      | (Pkg p1, Pkg p2) => ClPackage.packageEqual (p1, p2)
      | (RandomState r1, RandomState r2) => r1 = r2
      | (Readtable (ClReadtable r1), Readtable (ClReadtable r2)) => #id r1 = #id r2
      | (Restart (ClRestart r1), Restart (ClRestart r2)) => #id r1 = #id r2
      | (Stream (ClStream s1), Stream (ClStream s2)) => #id s1 = #id s2
      | (Struct (ClStruct s1), Struct (ClStruct s2)) => #id s1 = #id s2
      | (Sym c1, Sym c2) => ClSym.equal (ClSym.cellSym c1, ClSym.cellSym c2)
      | (Fun f1, Fun f2) => Runtime.same (f1, f2)
      | _ => false

  fun objId (v : cl_val) : int =
    case v of
      Arr (ClArray a) => #id a
    | Clos (ClClosInstance c) => #id c
    | HashTab (ClHashTab h) => #id h
    | Pathname (ClPathname p) => #id p
    | Readtable (ClReadtable r) => #id r
    | Restart (ClRestart r) => #id r
    | Stream (ClStream s) => #id s
    | Struct (ClStruct s) => #id s
    | _ =>
        let
          val tag = valTag v
          val hint = objShapeHint v
          val idx = Int.mod (Int.abs (tag * 131 + hint), objIdBucketCount)
          val bucket = Array.sub (objIdBuckets, idx)
          fun find [] =
                let
                  val id = !nextLazyId
                  val () = nextLazyId := id + 1
                  val () = Array.update (objIdBuckets, idx, (v, id) :: bucket)
                in
                  id
                end
            | find ((x, id) :: rest) =
                if sameHeapObj (x, v) then id else find rest
        in
          find bucket
        end
end
