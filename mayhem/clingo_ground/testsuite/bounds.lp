p(X,Y) :- X = 1..3, Y = X+1..X*2, 2*X+3*Y < 20, -X <= Y.
r(X) :- p(X,_), #count{ Y : p(X,Y) } >= 2.
#show r/1.
