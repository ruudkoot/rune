-- rows: N27 lib.foreignctypes.data.cchar lib.foreignctypes.data.cintmax lib.foreignctypes.data.cintptr lib.foreignctypes.data.cllong lib.foreignctypes.data.clong lib.foreignctypes.data.cptrdiff lib.foreignctypes.data.cschar lib.foreignctypes.data.cshort lib.foreignctypes.data.csigatomic lib.foreignctypes.data.csize lib.foreignctypes.data.cuchar lib.foreignctypes.data.cuint lib.foreignctypes.data.cuintmax lib.foreignctypes.data.cuintptr lib.foreignctypes.data.cullong lib.foreignctypes.data.culong lib.foreignctypes.data.cushort lib.foreignctypes.data.cwchar lib.foreignctypes.data.cclock lib.foreignctypes.data.ctime lib.foreignctypes.data.cdouble lib.foreignctypes.data.cfloat
-- Report 2010 8.4.2 and 28 (N27): Foreign.C.Types' newtypes are not exported abstractly, as 8.4.2 says the module's
-- are, so that a foreign declaration of another module marshals one at its constructor: here C's abs, labs, llabs,
-- fabs and fabsf at CInt, CLong, CLLong, CDouble and CFloat, and each of 28.1.1 to 28.1.3's 23 types made and taken
-- apart by its constructor. Its lines are the same under every profile, and GHC 9.4.7's.
module Main (main) where

import Foreign.C.Types (CChar(CChar), CSChar(CSChar), CUChar(CUChar), CShort(CShort), CUShort(CUShort),
                        CInt(CInt), CUInt(CUInt), CLong(CLong), CULong(CULong), CPtrdiff(CPtrdiff), CSize(CSize),
                        CWchar(CWchar), CSigAtomic(CSigAtomic), CLLong(CLLong), CULLong(CULLong),
                        CIntPtr(CIntPtr), CUIntPtr(CUIntPtr), CIntMax(CIntMax), CUIntMax(CUIntMax),
                        CClock(CClock), CTime(CTime), CFloat(CFloat), CDouble(CDouble))

foreign import ccall unsafe "stdlib.h abs"   c_abs   :: CInt -> CInt
foreign import ccall unsafe "stdlib.h labs"  c_labs  :: CLong -> CLong
foreign import ccall unsafe "stdlib.h llabs" c_llabs :: CLLong -> CLLong
foreign import ccall unsafe "math.h fabs"    c_fabs  :: CDouble -> CDouble
foreign import ccall unsafe "math.h fabsf"   c_fabsf :: CFloat -> CFloat

main :: IO ()
main = do
  -- the representation, through the constructor
  case c_abs (CInt (-42)) of CInt n -> print (n, toInteger n)
  case c_labs (CLong (-7)) of CLong n -> print (toInteger n)
  case c_llabs (CLLong (-9000000000)) of CLLong n -> print n
  case c_fabs (CDouble (-2.5)) of CDouble d -> print d
  case c_fabsf (CFloat (-1.25)) of CFloat f -> print f
  -- each type made by its constructor and taken apart by it
  print [toInteger (case CChar 65 of CChar x -> x), toInteger (case CSChar (-1) of CSChar x -> x),
         toInteger (case CUChar 255 of CUChar x -> x), toInteger (case CShort (-300) of CShort x -> x),
         toInteger (case CUShort 60000 of CUShort x -> x), toInteger (case CUInt 4000000000 of CUInt x -> x),
         toInteger (case CULong 70000 of CULong x -> x), toInteger (case CPtrdiff (-5) of CPtrdiff x -> x),
         toInteger (case CSize 12 of CSize x -> x), toInteger (case CWchar 66 of CWchar x -> x),
         toInteger (case CSigAtomic 3 of CSigAtomic x -> x),
         toInteger (case CULLong 18000000000000000000 of CULLong x -> x),
         toInteger (case CIntPtr (-8) of CIntPtr x -> x), toInteger (case CUIntPtr 8 of CUIntPtr x -> x),
         toInteger (case CIntMax (-9) of CIntMax x -> x), toInteger (case CUIntMax 9 of CUIntMax x -> x),
         toInteger (case CClock 10 of CClock x -> x), toInteger (case CTime 11 of CTime x -> x)]
  print (CInt 5 + 1, CDouble 0.5 * 4, CFloat 3 / 2)
