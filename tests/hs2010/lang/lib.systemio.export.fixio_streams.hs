-- rows: lib.systemio.export.fixio
-- Report 2010 41: System.IO exports fixIO, the fixed point of an action: the value the action is given is the one
-- it gives, so that a cyclic structure is built in IO, the action run once; base 4.3's definition, over the
-- runtime's cell and its interleaving primitive (the haskell2010 roadmap's D25).
module Main (main) where

import System.IO

data Stream = Cons Int Stream

takeS :: Int -> Stream -> [Int]
takeS 0 _ = []
takeS n (Cons x s) = x : takeS (n - 1) s

main :: IO ()
main = do
  s <- fixIO (\s -> return (Cons 1 (Cons 2 s)))
  print (takeS 5 s)
  xs <- fixIO (\xs -> do putStrLn "once"; return (1 : map (* 2) xs))
  print (take 6 (xs :: [Integer]))
