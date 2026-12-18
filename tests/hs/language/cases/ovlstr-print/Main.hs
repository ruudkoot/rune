-- E5's P18i under -XOverloadedStrings: `print "hello"` is (Show a,
-- IsString a), which defaulting resolves to String, after Integer and
-- Double (GHC's rule, overloaded_strings.rst)
module Main where
main :: IO ()
main = print "hello"
