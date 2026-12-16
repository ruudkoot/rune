-- DoAndIfThenElse (Haskell 2010's 3.6: if exp [;] then exp [;] else exp)
module Main where

main :: IO ()
main = do
  let c = True
  if c
  then putStrLn "then"
  else putStrLn "else"
  if not c then putStrLn "a"; else putStrLn "b"
  r <- if c
       then return 1
       else return (2 :: Int)
  print r
