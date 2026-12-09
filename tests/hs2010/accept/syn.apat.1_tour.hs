-- rows: syn10.pat.1 syn10.pat.2 syn10.lpat.2 syn10.lpat.1 syn10.lpat.3 syn.apat.2 syn.apat.3 syn.apat.4 syn.apat.5 syn.apat.6 syn.apat.7 syn.apat.8 syn.apat.9 syn.fpat.1 syn.gcon.1 syn.gcon.2 syn.gcon.3 syn.gcon.4 syn.var.1 syn.qvar.1 syn.con.1 syn.qcon.1 syn.varop.1 syn.qvarop.1 syn.conop.1 syn.qconop.1 syn.op.1 syn.qop.1 syn.gconsym.1 syn.funlhs.1 syn10.funlhs.2 syn.funlhs.5 syn.r.funlhs.oneapat syn.r.funlhs.paren syn.r.decl.pat0.h2010 syn.r.pat.neg syn.r.pat.notnested.neg syn.r.qcon.gconsym syn.r.qconop.colon
-- Report 2010 10.5: pat and the patterns it holds in each form, negative literals, constructors and operators in
-- their forms, and funlhs in each of its forms. Haskell 2010's copy of tests/hs/accept/syn.pat.1_tour (98's
-- syn.pat.1), naming 2010's syn10 rows for 98's pat, lpat6 and pat10, with no n+k pattern (2010 removes it):
-- `a + 1 = a` and `y -1 = y` define (+) and (-) (syn.r.decl.pat0.h2010), and Data.Complex is 98's Complex.
module Main (main) where

import qualified Data.Complex as Cx

infixl 5 :<
infixr 5 :>
infix 4 =.=

data L = Nil | L :< Int
data R = End | Int :> R
data T = C Int Int | D { da :: Int, db :: Int } | E | Int `F` Int

f :: L -> Int
f (Nil :< a :< b) = a + b
f _ = 0

g :: R -> Int
g (a :> b :> End) = a + b
g _ = 0

h :: T -> Int
h (C 1 n) = n
h (C (-1) _) = -1
h D { da = x, db = _ } = x
h D {} = 0
h t@E = case t of E -> 2
h (a `F` b) = a + b

m :: (Int, [Int], Maybe Int, ()) -> Int
m (x, [y, z], ~(Just w), ()) = x + y + z + w
m (_, [], _, _) = 0
m _ = 1

p :: [Int] -> Int
p ((:) x _) = x
p [] = 0

q :: Cx.Complex Double -> (Int, Int) -> Double
q ((Cx.:+) re _) ((,) _ _) = re

(=.=) :: Int -> Int -> Bool
x =.= y = x == y

(f2 x) y = x + y :: Int
(x `g2` y) z = x + y + z :: Int

main :: IO ()
main = do
  print (f (Nil :< 1 :< 2), g (1 :> 2 :> End), h (1 `Main.F` 2), m (1, [2, 3], Just 4, ()))
  print (p [1], q (1 Cx.:+ 2) (3, 4), 1 =.= 1, f2 1 2, g2 1 2 3)
  print (let { a + 1 = a } in 5 + 1 :: Int, let { y -1 = y } in 5 - 1 :: Int, 1 `Prelude.div` 1)
  print ((Main.:<) Nil 1 `seq` (), 1 : [], (Prelude.+) 1 2)
