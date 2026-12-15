{-# LANGUAGE MonoLocalBinds #-}
module Main where
-- k and n name x, not generalised; s names nothing, generalised; h's predicates,
-- not generalised, are deferred to p's, which defaults them
f :: Int -> (Int, Double)
f x = let k = x
          n = 2 + 0 * k
          s y = y * 1.5
      in (n, s 2)
p :: Bool -> String
p x = let h y = (show (y + 1), x) in fst (h 2)
main :: IO ()
main = print (f 3) >> putStrLn (p True)
