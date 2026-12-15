module Main (main) where
pair :: Int `Either` Bool
pair = Left 1
main :: IO ()
main = print pair
