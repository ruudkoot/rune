-- PostfixOperators: a left section `(e op)` is `op e`, so an operator of
-- one argument is a postfix one; of two, the section is the partial
-- application it was.
-- GHC 9.4.7 prints the same.
module Main (main) where

(!) :: Integer -> Integer
(!) n = product [1 .. n]

(%%) :: Int -> Int -> Int
x %% y = x * 10 + y

data T = T Int Int deriving Show

main :: IO ()
main = do
  print ((5 !), (3 !) + 1)
  print (map (4 %%) [1, 2])
  print (map (7 `T`) [8, 9])
  print ((2 `subtract`) 10)
