.G1
define mac { $1 + $2 }
thru mac
thru { $1 * $2 } until "end"
thru X $1 X
thru % body %
throughname = 1
.G2
