-- BangPatterns in Sestoft's trees (--match=sestoft, D14): a bang on a value
-- the tree has evaluated already, by a test of an earlier clause or column,
-- adds nothing, and one on a value it has not evaluates it where the
-- Report's order does: each function here passes over its clauses or
-- evaluates its arguments in the order the Report gives. GHC 9.4.7 prints
-- the same and ends the same.
module Main (main) where

-- the second column's bang only once the first has matched
f :: Bool -> Int -> Int
f True !_ = 1
f False _ = 2

-- a bang on a value the first clause has tested
g :: [Int] -> Int
g [] = 0
g !xs = length xs

-- a bang on a field of a constructor the tree takes apart
h :: Maybe (Int, Int) -> Int
h (Just (!a, _)) = a
h Nothing = 0

-- a bang in the first column, and a constructor in the second
k :: Int -> Bool -> Int
k !n True = n
k _ False = -1

-- a bang under an as-pattern
l :: Maybe Int -> Int
l m@(!_) = case m of { Just v -> v; Nothing -> 0 }

-- a guard after the bangs: the next clause's bang finds a evaluated
p :: Int -> Int -> Int
p !a b | a > b = a
p !_ !b = b

main :: IO ()
main = do
  print (f False undefined)
  print (f True 3)
  print (g [], g [1, 2, 3])
  print (h (Just (4, undefined)), h Nothing)
  print (k 5 True, k 6 False)
  print (l (Just 7), l Nothing)
  print (p 9 8, p 1 2)
  print (k undefined False)
