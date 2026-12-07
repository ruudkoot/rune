-- The guards of a clause see its where's bindings, made once for them all (3.17.3's rule (c): the bindings
-- before the guards): a binding the first guard forces and the next needs is not made again, though the first
-- guard's test is one of the trees'. f n costs about n; with the bindings made again for each guard, about 2^n.
-- where.budget: the count at 2n against n.
module Main (main) where

f :: Int -> Maybe Int -> Int
f n m
  | Just k <- m, w > k = w
  | otherwise = w + 1
  where w = if n == 0 then 0 else f (n - 1) m

main :: IO ()
main = do
  n <- readLn
  print (f n (Just 1000000))
