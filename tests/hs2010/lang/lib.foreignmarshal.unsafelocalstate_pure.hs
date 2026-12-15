-- Report 2010 30: Foreign.Marshal's unsafeLocalState (base 4.3's; the haskell2010 roadmap's M16) packages as pure
-- functions actions that do what 30 allows: local allocation, reads and writes of that storage, and a foreign
-- function whose only effect is to write it (C's frexp, its exponent through a pointer). The functions are used
-- as any pure function is, in a list and a map. Foreign.Marshal re-exports Alloc's, Array's and Utils' names that
-- the program uses. GHC 9.4.7 prints the same.
module Main (main) where

import Foreign.C.Types (CInt(..))
import Foreign.Ptr (Ptr)
import Foreign.Storable (peek, peekElemOff)
import Foreign.Marshal

foreign import ccall unsafe "math.h frexp" c_frexp :: Double -> Ptr CInt -> IO Double

-- the mantissa in [0.5, 1) and the exponent of 2
frexp :: Double -> (Double, Int)
frexp x = unsafeLocalState (alloca (\e -> c_frexp x e >>= \m -> peek e >>= \n -> return (m, fromIntegral n)))

-- a list summed through an array of local storage, reversed by reading it backwards
throughArray :: [Int] -> (Int, [Int])
throughArray xs =
  unsafeLocalState (withArrayLen xs (\n p -> peekArray n p >>= \ys ->
                                       mapM (\i -> peekElemOff p i) [n - 1, n - 2 .. 0] >>= \zs ->
                                       return (sum ys, zs)))

-- a value copied by C's memcpy between two blocks of local storage
copied :: Double -> Double
copied d = unsafeLocalState (with d (\s -> allocaBytes 8 (\t -> copyBytes t s 8 >> peek t)))

main :: IO ()
main = do
  print (map frexp [1, 8, 0.375, -40])
  print (throughArray [1 .. 10], throughArray [])
  print (map copied [0.5, -2.25])
