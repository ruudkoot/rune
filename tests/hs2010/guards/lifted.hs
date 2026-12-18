-- Arms of Sestoft's trees at -O2 (D14's C) reached at several leaves: each a function of its clause's variables and
-- its tests', bound once outside the tree
module Main where

h :: Maybe [Int] -> Int
h m | Just (x:y:_) <- m, x > y = x - y
    | Just (z:_) <- m = z * 100
    | otherwise = 7
h _ = error "unreached"

k :: Either (Maybe Int) [Int] -> Maybe Int -> Int
k e n | Left (Just a) <- e, Just b <- n, a > b = a
      | Left m <- e, Just c <- m = c + 1000
k (Right (_:_)) (Just d) = d
k (Right []) _ = -1
k _ _ = -2

main :: IO ()
main = do
  print (map h [Just [5, 2], Just [2, 5], Just [3], Just [], Nothing])
  print [k (Left (Just 5)) (Just 1), k (Left (Just 1)) (Just 5), k (Left (Just 1)) Nothing, k (Left Nothing) (Just 1),
         k (Right [1]) (Just 9), k (Right []) Nothing, k (Right [1]) Nothing]
