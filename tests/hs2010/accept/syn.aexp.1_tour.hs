-- rows: syn10.exp.1 syn10.exp.2 syn10.lexp.1 syn10.lexp.2 syn10.lexp.3 syn10.lexp.4 syn10.lexp.5 syn10.lexp.6 syn.fexp.1 syn.aexp.2 syn.aexp.3 syn.aexp.4 syn.aexp.5 syn.aexp.6 syn.aexp.7 syn.aexp.8 syn.aexp.13 syn.aexp.14 syn.qual.1 syn.qual.2 syn.qual.3 syn.alts.1 syn.alt.1 syn.alt.2 syn.alt.3 syn10.gdpat.1 syn.stmts.1 syn.stmt.1 syn.stmt.2 syn.stmt.3 syn.stmt.4 syn.fbind.1 syn.decls.1 syn.rhs.1 syn.rhs.2 syn10.gdrhs.1 syn.r.exp.sigprec syn.r.neg.prec syn.r.neg.lowerop syn.r.exp10.opoperand syn.r.update.notqcon syn.r.construct.empty syn.r.list.nonempty syn.r.stmts.emptystmt syn.r.decls.empty syn.r.tuple.k
-- Report 2010 10.5: exp and the expressions it holds in each form: a signature with a context, operators of each
-- associativity, prefix minus, the forms of exp10 and of aexp, qualifiers, alternatives, statements and field
-- bindings; and right-hand sides with guards and where.
-- Haskell 2010's copy of tests/hs/accept/syn.exp.1_tour (98's syn.exp.1), naming 2010's syn10 rows for 98's exp,
-- exp10, gdpat and gdrhs, and none of 98's precedence-indexed families, which 2010 removes.
module Main (main) where

data R = R { a :: Int, b :: Int } deriving Show

infix 4 ===
(===) :: Int -> Int -> Bool
x === y = x == y

sign :: Int -> Int
sign n
  | n > 0 = 1
  | n < 0 = -1
  | otherwise = 0
  where {}

main :: IO ()
main = do
  let { r = R { a = 1, b = 2 } ; s = r { a = 3 } { b = 4 } }
  print (s, R {} `seq` (), (- 1))
  x <- return (1 :: Int)
  ;
  print [ y * 2 | y <- [1 .. 3], let z = y, odd z, Just w <- [Just y] ]
  print ([1 ..] !! 2 :: Int, [1, 3 ..] !! 2 :: Int, [1 .. 5 :: Int], [1, 3 .. 9 :: Int], [] :: [Int])
  print (if x === 1 then "one" else "other", case x of { 1 | x > 0 -> "pos" where {} ; _ -> "no" ; })
  print ((\p q -> p + q) 1 2 :: Int, let f n = n * 2 in f x, - x * 2, - x + 1)
  print (x == - 1, sign x, (1 :: Num a => a) + x, (x, x), [x])
  print ((x), (,) x x, (:) x [], (), let {} in x)
  print (x + let y = 1 in y, Just x >>= \v -> Just v)
  return ()
