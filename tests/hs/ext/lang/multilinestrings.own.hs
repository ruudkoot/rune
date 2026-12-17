-- MultilineStrings: rhc's own cases (GHC 9.4.7 has no MultilineStrings,
-- and these are judged from GHC 9.14.1's source): lines of a string left
-- of its layout block's column, inside the one token and so no line of
-- the block; a string's pattern; escapes of each kind, read after the
-- indentation is taken away; a tab in a line's indentation, to the next
-- multiple of 8; characters past ASCII; and bare quotes.
module Main (main) where

greet :: String -> String
greet """hi""" = "pattern"
greet s = s

main :: IO ()
main = do
  let s = """
  first
    second
"""
  print s
  putStrLn (greet """hi""")
  print """
        \x41\SOH\^A\1234\o101 ok
	tabbed
        λ → ∀
        """
  print (length """a""b""c""")
