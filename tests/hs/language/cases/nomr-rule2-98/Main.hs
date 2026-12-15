module Main where
-- s is restricted, its Show left open to the end of the module, where no default resolves it
s = show
main :: IO ()
main = putStrLn "unused"
