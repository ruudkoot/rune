-- ViewPatterns under Sestoft's order (--match=sestoft): clauses with views
-- among those the tree takes apart, each such clause matched in the
-- Report's order where the tree reaches it, and passed over where what the
-- tree knows refutes it before its view; a view whose result is not
-- matched is not applied. GHC 9.4.7 prints the same.
module Main (main) where

f :: Maybe Int -> Int -> Int
f Nothing _ = 0
f (Just ((> 5) -> True)) 0 = 1
f (Just n) ((* 2) -> 4) = n
f (Just _) (const (error "applied") -> _) = 3

g :: [Int] -> Either Int Int -> String
g [] (Left _) = "a"
g (x : _) (Left (subtract x -> 0)) = "b"
g _ (Right (even -> True)) = "c"
g (_ : (length -> 2)) _ = "d"
g _ _ = "e"

main :: IO ()
main = do
  print [f Nothing 9, f (Just 7) 0, f (Just 7) 2, f (Just 3) 0, f (Just 1) 5]
  putStrLn (concat [g [] (Left 1), g [1] (Left 1), g [1] (Left 2), g [] (Right 2), g [1, 2, 3] (Right 1), g [] (Right 1)])
