-- QualifiedDo: `M.do` is a `do` block whose `>>=`, `>>` and `fail` are
-- those the qualifier `M` names (3.14's translation), here a logger's of no
-- Monad instance (Steps) and a module's of no `fail` (NoFail), which a
-- block whose patterns cannot fail never names: a variable, `_`, `~p`, a
-- tuple and `x@p` of them. A constructor's pattern can fail, `()` and one of
-- a type of one constructor among them, as GHC 9.4.7's renamer has it. A
-- `let` is a `let`, the last statement is the block's value, braces are as
-- `do`'s, and an ordinary `do`, inside or beside, is Monad's. GHC 9.4.7
-- prints the same.
module Main (main) where

import Steps (step, done, runSteps)
import qualified Steps as S
import qualified NoFail as N

data Two = Two Int Int
newtype Wrap = Wrap Int

counted :: S.Steps Int
counted = S.do
  a <- step "one" 1
  step "two" ()
  let b = a + 1
  c <- step "three" (b * 10)
  done (a + b + c)

-- a pattern that can fail: Steps' `fail` where it does
stopped, matched :: S.Steps Int
stopped = S.do
  a <- step "start" 5
  Just b <- step "lookup" (lookup a [(1, 2)])
  done b
matched = S.do
  Just b <- step "lookup" (lookup 1 [(1, 2)])
  [c, d] <- step "pair" [b, b + 1]
  done (c * d)

pairs :: [Int]
pairs = N.do
  (a, b) <- [(1, 2), (3, 4)]
  ~(Two c d) <- [Two a b, Two b a]
  v@(e, _) <- [(c * d, d)]
  _ <- [v, v]
  f <- [e]
  [f]

-- constructors' patterns that cannot fail at run time, which Steps' `fail`
-- is named for all the same
wrapped :: S.Steps Int
wrapped = S.do
  Two a b <- step "two" (Two 6 7)
  Wrap c <- done (Wrap (a * b))
  () <- step "unit" ()
  done c

nested :: S.Steps [Int]
nested = S.do { xs <- done (do { x <- [1, 2]; [x, 10 * x] }); step "nested" xs }

main :: IO ()
main = do
  putStrLn (runSteps counted)
  putStrLn (runSteps stopped)
  putStrLn (runSteps matched)
  print pairs
  putStrLn (runSteps wrapped)
  putStrLn (runSteps nested)
  putStrLn (runSteps (S.do done 'c'))
