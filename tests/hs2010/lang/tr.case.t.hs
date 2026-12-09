-- rows: tr.case.u tr.case.v
-- Report 2010 3.17.3, Figure 3.3: the rules (t), (u) and (v), a case of () with a pattern guard, a let guard and a
-- boolean guard, each beside its right-hand side; (t)'s pattern failing falls to e', and a lazy one does not force
-- e0; (u)'s declarations are lazy.
module Main (main) where

t1, t2 :: Maybe Int -> String
t1 m = case () of { () | Just n <- m -> show n; _ -> "none" }
t2 m = case m of { Just n -> show n; _ -> "none" }

u1, u2 :: Int -> Int
u1 x = case () of { () | let { y = x * 2 ; z = y + 1 } -> z; _ -> 0 }
u2 x = let { y = x * 2 ; z = y + 1 } in z

v1, v2 :: Int -> String
v1 x = case () of { () | x > 0 -> "pos"; _ -> "nonpos" }
v2 x = if x > 0 then "pos" else "nonpos"

main :: IO ()
main = do
  print (map t1 [Just 1, Nothing], map t2 [Just 1, Nothing])
  print (case () of { () | (1, y) <- (2 :: Int, 3 :: Int) -> y; _ -> 0 }, case (2 :: Int, 3 :: Int) of { (1, y) -> y; _ -> 0 })
  print (case () of { () | ~(_, _) <- (undefined :: (Int, Int)) -> "lazy"; _ -> "forced" })
  print (map u1 [1, 2], map u2 [1, 2])
  print (case () of { () | let { w = undefined :: Int } -> "taken"; _ -> "other" })
  print (map v1 [1, 0], map v2 [1, 0])
