-- PatternGuards (Haskell 2010's 3.13): a guard of qualifiers, a pattern's, a `let`'s and a boolean
module Main where

classify :: [(Int, String)] -> Int -> String
classify env n
  | Just s <- lookup n env, let t = s ++ "!", n > 0 = t
  | otherwise = "none"

main :: IO ()
main = mapM_ (putStrLn . classify [(1, "one"), (-2, "minus two")]) [1, -2, 3]
