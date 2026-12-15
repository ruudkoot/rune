-- The haskell2010 roadmap's M16 (D30): a program of Foreign.Ptr and Foreign.Storable, without Foreign.ForeignPtr,
-- whose main is the desugarer's wrapper as it was.
module Main (main) where

import Data.Int (Int32)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peek, poke)
import Foreign.Marshal.Alloc (alloca)

main :: IO ()
main = alloca (\p -> poke p (42 :: Int32) >> peek (p :: Ptr Int32)) >>= print
