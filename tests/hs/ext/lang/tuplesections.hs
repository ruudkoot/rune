-- TupleSections: a tuple with components missing is the function of them,
-- in order: `(, e)` is `\x -> (x, e)`, `(e1, , e3)` is `\x -> (e1, x, e3)`.
-- GHC 9.4.7 prints the same.
module Main (main) where

pairs :: [(Int, Char)]
pairs = map (, 'x') [1, 2, 3]

main :: IO ()
main = do
  print pairs
  print (map ('a',) [True, False])
  print (map (1 :: Int, , 3 :: Int) "ab")
  print (zipWith3 (, , True, ) "ab" [1, 2 :: Int] ["x", "y"])
  print ((,,) 'a' 'b' 'c', (,) (1 :: Int) (2 :: Int), (1 :: Int, 2 :: Int))
  let k = (, (length "four"))
  print (k "s", fst (k ()))
