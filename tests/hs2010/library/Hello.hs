-- G1's hello (the haskell2010 roadmap's G1): a 2010 program with a pattern guard, from the 2010 library, on Core's
-- interpreter and on the VM (hs2010/library/hello).
main :: IO ()
main = putStrLn (greet (Just "world"))
  where greet m | Just w <- m = "hello, " ++ w
                | otherwise   = "hello"
