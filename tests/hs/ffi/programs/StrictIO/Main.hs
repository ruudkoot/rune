-- A local IO loop strict in its counter at -O2 in Haskell 2010 (the
-- haskell98 roadmap's M24, D50): Foreign.C.String's lengthArray0, under
-- peekCString and peekCWString, and a loop of the program's own of its
-- shape, its counter returned under IO's cast after a peekElemOff, a value
-- more evaluated than IO's field. Before, rhc -O2 stopped at that cast.
module Main (main) where

import Foreign.Ptr (Ptr)
import Foreign.Storable (Storable(peekElemOff))
import Foreign.Marshal.Alloc (free)
import Foreign.Marshal.Array (newArray0)
import Foreign.C.String (newCString, peekCString, newCWString, peekCWString)
import Data.Int (Int8)

lengthTo :: (Storable a, Eq a) => a -> Ptr a -> IO Int
lengthTo marker p = loop 0
  where
    loop i = i `seq` (peekElemOff p i >>= \x -> if x == marker then return i else loop (i + 1))

count :: Int -> IO Int
count n = loop 0
  where
    loop i = i `seq` (if i >= n then return i else loop (i + 1))

main :: IO ()
main = do
  count 5 >>= print
  s <- newCString "a C string"
  peekCString s >>= putStrLn
  free s
  w <- newCWString "a wide string"
  peekCWString w >>= putStrLn
  free w
  a <- newArray0 0 [7, 8, 9 :: Int8]
  lengthTo 0 a >>= print
  free a
