#const n=3.
{ a(1..n) }.
:- a(X), a(Y), X < Y, not b.
b :- a(2).
#minimize { X@1 : a(X) }.
#external c.
#show a/1.
#theory t { term { + : 1, binary, left }; &a/0 : term, any }.
&a { 1+2 : b }.
