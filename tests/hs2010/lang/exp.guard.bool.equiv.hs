-- rows: exp.guard.bool syn10.guard.3
-- Report 2010 3.13: a boolean guard succeeds where it is True and binds nothing, the same as `True <- g`, alone or
-- among other qualifiers.
module Main (main) where

sign1, sign2 :: Int -> String
sign1 n
  | n > 0 = "positive"
  | n < 0, even n = "negative even"
  | otherwise = "other"
sign2 n
  | True <- n > 0 = "positive"
  | True <- n < 0, True <- even n = "negative even"
  | True <- otherwise = "other"

main :: IO ()
main = print (map sign1 xs == map sign2 xs, map sign1 xs)
  where xs = [3, -4, -3, 0]
