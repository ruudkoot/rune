-- E10's item 1 (results/E10/progs/Basic.hs), for Haskell 2010: the four kinds of import, lowered to the VM's foreign
-- and foreign_callback.
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..), CSize(..))
import Foreign.C.String (CString, newCString)

-- a pure static import (8.4.3's own example)
foreign import ccall "math.h sin" c_sin :: Double -> Double
foreign import ccall "math.h pow" c_pow :: Double -> Double -> Double
-- a pure import through a newtype of a basic type
foreign import ccall "stdlib.h abs" c_abs :: CInt -> CInt
-- a static import of an IO function, over a CString marshalled by hand
foreign import ccall "stdio.h puts" c_puts :: CString -> IO CInt
foreign import ccall "stdio.h fflush" c_fflush :: Ptr () -> IO CInt
-- a nullary IO import
foreign import ccall unsafe "stdlib.h rand" c_rand :: IO CInt
foreign import ccall "stdlib.h srand" c_srand :: CInt -> IO ()

type Cmp = Ptr CInt -> Ptr CInt -> IO CInt
-- an & import of a function's address, and a dynamic stub to call it
foreign import ccall "stdlib.h &qsort" p_qsort :: FunPtr (Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ())
foreign import ccall "dynamic" callQsort :: FunPtr (Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ())
                                          -> Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()
-- the same function statically
foreign import ccall "stdlib.h qsort" c_qsort :: Ptr CInt -> CSize -> CSize -> FunPtr Cmp -> IO ()
-- a wrapper: a Haskell function made a C function pointer, qsort's comparator
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

compareCInt :: Cmp
compareCInt a b = do
  x <- peek a
  y <- peek b
  return (if x < y then -1 else if x > y then 1 else 0)

descending :: Cmp
descending a b = compareCInt b a

fill :: Ptr CInt -> [CInt] -> IO ()
fill p xs = sequence_ [pokeElemOff p i x | (i, x) <- zip [0 ..] xs]

dump :: Ptr CInt -> Int -> IO [CInt]
dump p n = mapM (peekElemOff p) [0 .. n - 1]

main :: IO ()
main = do
  print (c_sin 0.5)
  print (c_pow 2 10)
  print (c_abs (-42))
  s <- newCString "hello from puts"
  r <- c_puts s
  _ <- c_fflush nullPtr
  print r
  c_srand 7
  a <- c_rand
  b <- c_rand
  print (a /= b)
  let xs = [5, 3, 9, 1, 7, 2, 8] :: [CInt]
      n = length xs
  arr <- mallocBytes (4 * n)
  fill arr xs
  cmp <- mkCmp compareCInt
  c_qsort arr (fromIntegral' n) 4 cmp
  dump arr n >>= print
  desc <- mkCmp descending
  callQsort p_qsort arr (fromIntegral' n) 4 desc
  dump arr n >>= print
  freeHaskellFunPtr cmp
  freeHaskellFunPtr desc
  free arr
  where fromIntegral' = fromInteger . toInteger
