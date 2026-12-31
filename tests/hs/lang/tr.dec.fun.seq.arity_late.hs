-- Report 4.4.3.1 and 6.2: late x = seq x (\y -> x + y) is a function of one argument, whose value is a bottom where x is,
-- wherever the program takes it from: here from a list, so that no call of it is known.
module Main (main) where

late :: Int -> Int -> Int
late x = seq x (\y -> x + y)

two :: Int -> Int -> Int
two x y = x * y

given :: [Int -> Int -> Int]
given = [two, late]

main :: IO ()
main = do
  n <- fmap length getLine
  print (map (\f -> f 3 n) given)
  print (seq (head given undefined) (1 :: Int))
  print (seq (last given undefined) (1 :: Int))
