-- rows: syn10.exp.2 syn10.infixexp.1 syn10.infixexp.2 syn10.infixexp.3 syn10.lexp.1 syn10.lexp.2 syn10.lexp.3 syn10.lexp.4 syn10.lexp.5 syn10.lexp.6 syn10.aexp.9 syn10.aexp.10 syn.r.exp.sigprec syn.r.neg.prec syn.r.section.minus syn.r.family.h2010 exp.prec.family.h2010 exp.infixexp.flat
-- Report 2010 10.5 and 3: exp -> infixexp :: [context =>] type | infixexp, infixexp -> lexp qop infixexp | -
-- infixexp | lexp, with no family indexed by precedence: operators of each associativity and precedence and prefix
-- minus, flat and resolved by fixity (10.6); a signature outermost; each form of lexp, `if` with its optional
-- semicolons among them; and sections whose infixexp holds operators that bind tighter, `-` no right section.
module Main (main) where

infixl 1 <<<
infixr 0 >>>
infix 4 ===
(<<<), (>>>) :: Int -> Int -> Int
x <<< y = x * 10 + y
x >>> y = x * 100 + y
(===) :: Int -> Int -> Bool
x === y = x == y

main :: IO ()
main = do
  let x = 3 :: Int
  -- a signature signs the whole infixexp; a context in it
  print (x + 1 :: Int, (fromIntegral x :: Num a => a) + 1.5 :: Double)
  -- operators at 0, 1, 4, 6, 7 and 8 in one flat expression, and each associativity
  print (1 <<< 2 <<< 3, 1 >>> 2 >>> 3, x * 2 + 1 === 7, 2 ^ 3 ^ 2 :: Int)
  -- prefix minus: - a * b is -(a * b), - a + b is (-a) + b, and after an operator below 6
  print (- x * 2, - x + 1, x == - 3, (- 1), subtract 1 x)
  -- lexp's forms: a lambda, a let, a conditional with and without its semicolons, a case, a do, and fexp
  print ((\p q -> p - q) 5 x, let y = x * x in y + 1, if x > 2 then "big" else "small")
  if x > 2
  then putStrLn "then, after layout's semicolon"
  else putStrLn "else"
  print (if x > 0 ; then 'p' ; else 'n', case x of { 3 -> "three" ; _ -> "other" })
  r <- do { return (x + 1) }
  print (r, max x 10, negate x)
  -- sections: (infixexp qop) and (qop<-> infixexp), the infixexp binding tighter than the section's operator
  print (map (2 * 3 +) [1, 2], map (+ 2 * 3) [1, 2], map (x * 2 <<<) [5], map (`div` 2) [7, 9 :: Int])
  print (map (1 <<< 2 >>>) [3], (subtract 1 . (* 2)) x)
