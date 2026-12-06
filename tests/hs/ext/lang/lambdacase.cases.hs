-- LambdaCase: `\cases`, a lambda of several patterns that matches as a
-- function's equations do (4.4.3.1), guards falling through to the next
-- alternative; with no pattern, the first alternative whose guard holds.
-- GHC 9.4.7 prints the same.
module Main (main) where

zipWith' :: (a -> b -> c) -> [a] -> [b] -> [c]
zipWith' f = go
  where
    go = \cases
      (x : xs) (y : ys) -> f x y : go xs ys
      _ _ -> []

compareBy :: Int -> Int -> String
compareBy = \cases
  x y | x < y -> "less"
      | x > y -> "greater"
  0 0 -> "both zero"
  _ _ -> "equal"

pick :: Bool -> Int
pick b = (\cases | b -> 1
                 | otherwise -> 2)

single :: Maybe Int -> Int
single = \cases { (Just n) -> n; Nothing -> 0 }

main :: IO ()
main = do
  print (zipWith' (+) [1, 2, 3] [10, 20 :: Int])
  mapM_ (putStrLn . uncurry compareBy) [(1, 2), (3, 2), (0, 0), (4, 4)]
  print (pick True, pick False, single (Just 9), single Nothing)
