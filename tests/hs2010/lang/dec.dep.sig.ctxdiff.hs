-- rows: dec.dep.sig.group.h2010
-- Report 2010 4.5.1: mutual recursion through signed bindings makes no group, so f and g, and h and k, each call
-- the other with signatures whose contexts differ, which 4.5.2's identical contexts do not reach.
module Main (main) where

f :: Eq a => a -> Bool
f x = x == x || g True

g :: Ord a => a -> Bool
g y = y < y || f y

h :: Show a => a -> Int -> String
h x 0 = show x
h x n = k n (n - 1)

k :: Eq b => b -> Int -> String
k y n = if y == y then h n n else ""

main :: IO ()
main = do
  print (f 'c', g (1 :: Int))
  putStrLn (h 'q' 2)
