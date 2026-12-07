-- LambdaCase: `\case alts` is `\x -> case x of alts`, its alternatives a
-- layout block as `of`'s are, or in braces; guards and `where` as in `case`.
-- GHC 9.4.7 prints the same.
module Main (main) where

classify :: Int -> String
classify = \case
  0 -> "zero"
  n | n < 0 -> "negative"
    | even n -> "even"
    | otherwise -> odd'
    where odd' = "odd"

firstJust :: [Maybe a] -> Maybe a
firstJust = \case { [] -> Nothing; Just x : _ -> Just x; Nothing : rest -> firstJust rest }

nested :: Maybe (Either Int Bool) -> Int
nested = \case
  Nothing -> 0
  Just e -> (\case Left n -> n; Right b -> if b then 1 else 2) e

main :: IO ()
main = do
  mapM_ (putStrLn . classify) [0, -3, 4, 7]
  print (firstJust [Nothing, Just 'a', Just 'b'], firstJust ([] :: [Maybe Int]))
  print (map nested [Nothing, Just (Left 5), Just (Right True), Just (Right False)])
  print (map (\case { 'a' -> 'b'; c -> c }) "banana")
