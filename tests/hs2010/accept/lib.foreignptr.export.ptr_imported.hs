-- rows: lib.foreignmarshalalloc.export.alloca lib.foreignmarshalalloc.export.allocabytes lib.foreignmarshalalloc.export.finalizerfree lib.foreignmarshalalloc.export.free lib.foreignmarshalalloc.export.malloc lib.foreignmarshalalloc.export.mallocbytes lib.foreignmarshalalloc.export.realloc lib.foreignmarshalalloc.export.reallocbytes lib.foreignptr.data.funptr lib.foreignptr.data.intptr lib.foreignptr.data.ptr lib.foreignptr.data.wordptr lib.foreignptr.export.alignptr lib.foreignptr.export.castfunptr lib.foreignptr.export.castfunptrtoptr lib.foreignptr.export.castptr lib.foreignptr.export.castptrtofunptr lib.foreignptr.export.freehaskellfunptr lib.foreignptr.export.funptr lib.foreignptr.export.intptr lib.foreignptr.export.intptrtoptr lib.foreignptr.export.minusptr lib.foreignptr.export.nullfunptr lib.foreignptr.export.nullptr lib.foreignptr.export.plusptr lib.foreignptr.export.ptr lib.foreignptr.export.ptrtointptr lib.foreignptr.export.ptrtowordptr lib.foreignptr.export.wordptr lib.foreignptr.export.wordptrtoptr lib.foreignstorable.class.storable lib.foreignstorable.export.storable
-- Report 2010 31, 35 and 37: Foreign.Ptr, Foreign.Storable and Foreign.Marshal.Alloc export what their export lists
-- give, each name imported by name and used at its type: Ptr and FunPtr types of kind * -> *, IntPtr and WordPtr of
-- kind *, the class Storable with its eight methods, given an instance at a type of the program's own.
module Main (main) where

import Foreign.Ptr (Ptr, nullPtr, castPtr, plusPtr, alignPtr, minusPtr,
                    FunPtr, nullFunPtr, castFunPtr, castFunPtrToPtr, castPtrToFunPtr, freeHaskellFunPtr,
                    IntPtr, ptrToIntPtr, intPtrToPtr, WordPtr, ptrToWordPtr, wordPtrToPtr)
import Foreign.Storable (Storable(sizeOf, alignment, peekElemOff, pokeElemOff, peekByteOff, pokeByteOff, peek, poke))
import Foreign.Marshal.Alloc (alloca, allocaBytes, malloc, mallocBytes, realloc, reallocBytes, free, finalizerFree)

ptrs :: (Ptr Int, Ptr Char, Int, Ptr Int)
ptrs = (nullPtr, castPtr (nullPtr :: Ptr Int), minusPtr (plusPtr nullPtr 8 :: Ptr ()) (nullPtr :: Ptr ()), alignPtr nullPtr 8)

funs :: (FunPtr (Int -> IO ()), FunPtr (IO ()), Ptr (), FunPtr ())
funs = (nullFunPtr, castFunPtr nullFunPtr, castFunPtrToPtr (nullFunPtr :: FunPtr ()), castPtrToFunPtr nullPtr)

release :: FunPtr (Int -> IO ()) -> IO ()
release = freeHaskellFunPtr

ints :: (IntPtr, Ptr (), WordPtr, Ptr ())
ints = (ptrToIntPtr nullPtr, intPtrToPtr 0, ptrToWordPtr nullPtr, wordPtrToPtr 0)

-- Storable's eight methods at a type of the program's own
newtype Cell = Cell Double

instance Storable Cell where
  sizeOf _ = 8
  alignment _ = 8
  peekElemOff p i = peekElemOff (castPtr p) i >>= \d -> return (Cell d)
  pokeElemOff p i (Cell d) = pokeElemOff (castPtr p) i d
  peekByteOff p o = peekByteOff p o >>= \d -> return (Cell d)
  pokeByteOff p o (Cell d) = pokeByteOff p o d
  peek p = peek (castPtr p) >>= \d -> return (Cell d)
  poke p (Cell d) = poke (castPtr p) d

allocs :: (IO (Ptr Cell), IO (Ptr ()), IO (Ptr Cell), IO (Ptr ()), IO (), FunPtr (Ptr Cell -> IO ()))
allocs = (malloc, mallocBytes 16, realloc (nullPtr :: Ptr ()), reallocBytes nullPtr 16, free (nullPtr :: Ptr ()), finalizerFree)

locals :: IO Int
locals = alloca (\p -> peek (p :: Ptr Int)) >> allocaBytes 8 (\p -> peek (p :: Ptr Int))

main :: IO ()
main = ptrs `seq` funs `seq` ints `seq` return ()
