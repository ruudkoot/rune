% The classic, in ISO Prolog. Run it on rprolog's interpreter, or compile and run:
%   bin/rprolog examples/hello.pl -g main
%   bin/rprolog examples/hello.pl -g main -o hello.rbc && bin/runevm hello.rbc
main :- write('Hello, world!'), nl.
