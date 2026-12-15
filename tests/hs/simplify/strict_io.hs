-- A local IO loop strict in its counter (the haskell98 roadmap's M24,
-- D50): at -O2 the strictness pass makes the loop a worker of an
-- evaluated Int, so that `return i` is the worker's evaluated counter under
-- IO's cast, a value more evaluated than IO's field, which CoreLint and
-- Core to Mid take as they take a function's result more evaluated than
-- its type (2010's Foreign.C.String has a lengthArray0 of this shape). Before,
-- rhc -O2 stopped at the cast, a lint failure or Core to Mid's.
module Main where

count :: Int -> IO Int
count n = loop 0
  where
    loop i = i `seq` (if i >= n then return i else loop (i + 1))

-- an action's result bound before the counter is returned, as
-- lengthArray0's peekElemOff is
position :: Int -> [Int] -> IO Int
position t xs = loop 0
  where
    loop i = i `seq` (if i >= length xs then return (-1)
                      else return (xs !! i) >>= \x -> if x == t then return i else loop (i + 1))

main :: IO ()
main = do
  count 5 >>= print
  count 0 >>= print
  position 4 [3, 1, 4, 1, 5] >>= print
  position 9 [3, 1, 4] >>= print
