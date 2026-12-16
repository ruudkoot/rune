-- rows: lib.foreignstableptr.castptrtostableptr lib.foreignstableptr.caststableptrtoptr lib.foreignstableptr.derefstableptr lib.foreignstableptr.freestableptr lib.foreignstableptr.inst.eqstableptra lib.foreignstableptr.inst.storablestableptra lib.foreignstorable.inst.storablestableptra ffi.type.basic
-- Report 2010 36 and 8.4.2: Foreign.StablePtr. A StablePtr is a basic foreign type, passed to C and back as an
-- argument and a result (memmove of no bytes gives back its first argument), and as qsort's elements, which its
-- comparator, a wrapper's Haskell function, takes back; castStablePtrToPtr and castPtrToStablePtr are inverses, and
-- Storable's 8 bytes hold one through memory. deRefStablePtr gives the value, unevaluated until it is used, of any
-- type, a function's too; freeStablePtr frees it, and Eq is the StablePtr's own, not its value's. GHC 9.4.7 prints
-- the same.
module Main (main) where

import Data.Int (Int32)
import Data.Word (Word64)
import Foreign.Ptr
import Foreign.StablePtr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes, free)

foreign import ccall "memmove" c_same :: StablePtr a -> StablePtr a -> Word64 -> IO (StablePtr a)

type Cmp = Ptr (StablePtr String) -> Ptr (StablePtr String) -> IO Int32
foreign import ccall "qsort" c_qsort :: Ptr (StablePtr String) -> Word64 -> Word64 -> FunPtr Cmp -> IO ()
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

main :: IO ()
main = do
  f <- newStablePtr (\n -> n * 2 + 1 :: Integer)
  f' <- c_same f f 0
  g <- deRefStablePtr f'
  print (g 20, f == f', castPtrToStablePtr (castStablePtrToPtr f) == f, castStablePtrToPtr f /= nullPtr)
  e <- newStablePtr (\n -> g n - 1)
  print (e == f, e /= f)

  let ws = ["stable", "pointers", "through", "qsort", "and", "back"]
  ps <- mapM newStablePtr ws
  arr <- mallocBytes (8 * length ws)
  sequence_ [pokeElemOff arr i p | (i, p) <- zip [0 ..] ps]
  cmp <- mkCmp (\a b -> do x <- peek a >>= deRefStablePtr
                           y <- peek b >>= deRefStablePtr
                           return (case compare x y of LT -> -1; EQ -> 0; GT -> 1))
  c_qsort arr (fromIntegral (length ws)) 8 cmp
  mapM (\i -> peekElemOff arr i >>= deRefStablePtr) [0 .. length ws - 1] >>= print
  print (sizeOf (head ps), alignment (head ps))
  mapM_ freeStablePtr ps
  free arr

  u <- newStablePtr (error "never forced" :: Int)
  freeStablePtr u
  freeStablePtr f
  freeStablePtr e
  putStrLn "freed"
