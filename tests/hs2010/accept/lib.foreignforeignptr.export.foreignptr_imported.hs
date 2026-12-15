-- rows: lib.foreignforeignptr.export.finalizerenvptr lib.foreignforeignptr.export.finalizerptr lib.foreignforeignptr.export.addforeignptrfinalizer lib.foreignforeignptr.export.addforeignptrfinalizerenv lib.foreignforeignptr.export.finalizeforeignptr lib.foreignforeignptr.export.newforeignptr lib.foreignforeignptr.export.newforeignptrenv lib.foreignforeignptr.export.newforeignptru lib.foreignforeignptr.export.withforeignptr lib.foreignforeignptr.export.castforeignptr lib.foreignforeignptr.export.touchforeignptr lib.foreignforeignptr.export.unsafeforeignptrtoptr lib.foreignforeignptr.export.mallocforeignptr lib.foreignforeignptr.export.mallocforeignptrarray lib.foreignforeignptr.export.mallocforeignptrarray0 lib.foreignforeignptr.export.mallocforeignptrbytes lib.foreignforeignptr.data.foreignptr lib.foreignforeignptr.type.finalizerenvptr lib.foreignforeignptr.type.finalizerptr lib.foreignstableptr.export.stableptr lib.foreignstableptr.export.castptrtostableptr lib.foreignstableptr.export.caststableptrtoptr lib.foreignstableptr.export.derefstableptr lib.foreignstableptr.export.freestableptr lib.foreignstableptr.export.newstableptr lib.foreignstableptr.data.stableptr
-- Report 2010 29 and 36: Foreign.ForeignPtr and Foreign.StablePtr export what their export lists give, each name
-- imported by name and used at its type: ForeignPtr and StablePtr types of kind * -> *, FinalizerPtr a the synonym
-- of FunPtr (Ptr a -> IO ()) and FinalizerEnvPtr env a of FunPtr (Ptr env -> Ptr a -> IO ()).
module Main (main) where

import Data.Word (Word8)
import Foreign.Ptr (Ptr, FunPtr, nullPtr, nullFunPtr)
import Foreign.ForeignPtr (ForeignPtr, FinalizerPtr, FinalizerEnvPtr,
                           newForeignPtr, newForeignPtr_, addForeignPtrFinalizer,
                           newForeignPtrEnv, addForeignPtrFinalizerEnv,
                           withForeignPtr, finalizeForeignPtr,
                           unsafeForeignPtrToPtr, touchForeignPtr, castForeignPtr,
                           mallocForeignPtr, mallocForeignPtrBytes, mallocForeignPtrArray, mallocForeignPtrArray0)
import Foreign.StablePtr (StablePtr, newStablePtr, deRefStablePtr, freeStablePtr,
                          castStablePtrToPtr, castPtrToStablePtr)

-- the synonyms, as 29.1 gives them
plain :: FinalizerPtr Word8
plain = nullFunPtr :: FunPtr (Ptr Word8 -> IO ())

withEnv :: FinalizerEnvPtr () Word8
withEnv = nullFunPtr :: FunPtr (Ptr () -> Ptr Word8 -> IO ())

-- a type of kind * -> * each
newtype Held f = Held (f Int)

made :: (Ptr Word8 -> IO (ForeignPtr Word8), Ptr Word8 -> IO (ForeignPtr Word8), Ptr Word8 -> IO (ForeignPtr Word8),
         IO (ForeignPtr Int), Int -> IO (ForeignPtr Word8), Int -> IO (ForeignPtr Int), Int -> IO (ForeignPtr Int))
made = (newForeignPtr plain, newForeignPtr_, newForeignPtrEnv withEnv nullPtr,
        mallocForeignPtr, mallocForeignPtrBytes, mallocForeignPtrArray, mallocForeignPtrArray0)

used :: ForeignPtr Word8 -> IO (Held ForeignPtr)
used fp = do
  addForeignPtrFinalizer plain fp
  addForeignPtrFinalizerEnv withEnv nullPtr fp
  _ <- withForeignPtr fp (\p -> return (p == unsafeForeignPtrToPtr fp))
  touchForeignPtr fp
  finalizeForeignPtr fp
  return (Held (castForeignPtr fp))

stable :: Int -> IO (Held StablePtr)
stable n = do
  s <- newStablePtr n
  _ <- deRefStablePtr s
  freeStablePtr s
  return (Held (castPtrToStablePtr (castStablePtrToPtr s)))

-- `used` names each operation at its type; a null finalizer is not called
main :: IO ()
main = do
  let (_, new_, _, _, _, _, _) = made
  fp <- new_ nullPtr
  _ <- withForeignPtr fp return
  _ <- stable 1
  putStrLn "imported"
